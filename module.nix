{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) types mkOption;

  # copy from
  # https://github.com/NixOS/nixpkgs/blob/63aa55f6f54c1ebd9fdf5746bdbe39fe229c74ff/pkgs/applications/editors/vim/plugins/vim-utils.nix#L171
  vimFarm =
    prefix: name: drvs:
    pkgs.linkFarm name (
      map (drv: {
        name = "${prefix}/${lib.getName drv}";
        path = drv;
      }) drvs
    );

  keymapType = types.submodule {
    options = {
      mode = mkOption { type = types.either types.str (types.listOf types.str); };
      lhs = mkOption { type = types.str; };
      rhs = mkOption { type = types.either types.str types.luaInline; };
      opts = mkOption { type = types.attrs; };
    };
  };

  expressions = {
    lua = mkOption {
      type = types.listOf (types.either types.str types.path);
      default = [ ];
      description = "Lua expressions or files to execute";
    };
    vim = mkOption {
      type = types.listOf (types.either types.str types.path);
      default = [ ];
      description = "Vim expressions or files to execute";
    };
  };

  luaFunctionCallType =
    name:
    types.submodule {
      options = {
        modulePath = mkOption {
          type = types.nullOr types.str;
          default = null;
          description = "Module path used to function";
        };
        function = mkOption {
          type = types.str;
          default = name;
        };
        args = mkOption {
          type = types.anything;
          default = { };
          description = "Argument passed to function";
        };
      };
    };

  configType = types.submodule {
    options = {
      after = mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = "This configuration has to be executed after given configurations.";
      };
      setup = mkOption {
        type = types.nullOr (luaFunctionCallType "setup");
        default = null;
        description = "Lua plugin setup";
      };
      plugins = mkOption {
        type = types.listOf types.package;
        default = [ ];
        description = "Vim plugin packages";
      };
      vars = mkOption {
        type = types.attrs;
        default = { };
        description = "Vim global variables";
      };
      opts = mkOption {
        type = types.attrs;
        default = { };
        description = "Vim options";
      };
      keymaps = mkOption {
        type = types.listOf keymapType;
        default = [ ];
      };
      lsp = mkOption {
        type = lspType;
        default = { };
        description = "Neovim built-in LSP configuration";
      };
    }
    // expressions;
  };

  lspType = types.submodule {
    options = {
      configs = mkOption {
        type = types.attrsOf types.attrs;
        default = { };
        description = "LSP server configurations passed to vim.lsp.config (use \"*\" for global defaults)";
      };
      enable = mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = "LSP server names passed to vim.lsp.enable";
      };
      keymaps = mkOption {
        type = types.listOf keymapType;
        default = [ ];
        description = "Buffer-local keymaps applied on LspAttach";
      };
      opts = mkOption {
        type = types.attrs;
        default = { };
        description = "Buffer-local Vim options applied on LspAttach";
      };
      on_attach = mkOption {
        type = types.nullOr (types.either types.path types.luaInline);
        default = null;
        description = "Callback function(client, bufnr) invoked on LspAttach";
      };
    };
  };
in
{
  options = {
    configs = mkOption {
      type = types.attrsOf configType;
      description = "NVim configurations";
    };

    enableFns = mkOption {
      type = types.listOf (types.functionTo types.bool);
      default = [ ];
      description = "Enable functions for a configuration module";
    };

    out = mkOption {
      internal = true;
      type = types.str;
    };
    packPath = mkOption {
      internal = true;
      type = types.path;
    };
    opt = mkOption {
      internal = true;
      type = types.attrsOf types.anything;
    };
    var = mkOption {
      internal = true;
      type = types.attrsOf types.anything;
    };
    config = mkOption {
      internal = true;
      type = types.attrsOf types.anything;
    };
  };

  config =
    let
      inherit (lib) optional optionals toposort;
      # lib.generators.toLua serializes Nix paths as strings, but they have to be
      # loaded as Lua files at runtime.
      pathsToLuaFile =
        val:
        if builtins.isPath val then
          luaFile val
        else if builtins.isList val then
          map pathsToLuaFile val
        else if builtins.isAttrs val && val.type or null != "derivation" && !types.luaInline.check val then
          builtins.mapAttrs (_: pathsToLuaFile) val
        else
          val;
      toLua = val: lib.generators.toLua { multiline = false; } (pathsToLuaFile val);
      toLuaFn = fn: args: "${fn}(${builtins.concatStringsSep "," (map toLua args)})";
      luaExpr = lib.generators.mkLuaInline;
      luaFile = path: luaExpr "assert(loadfile(${builtins.toJSON "${path}"}))()";
      toKeymap =
        def_opts: args:
        let
          at = builtins.elemAt args;
        in
        {
          mode = at 0;
          lhs = at 1;
          rhs = at 2;
          opts = def_opts // at 3;
        };

      configs =
        let
          enabledConfigs = lib.filterAttrs (
            name: cfg: builtins.all (f: f cfg) config.enableFns
          ) config.configs;
          listConfigs = lib.mapAttrsToList (name: cfg: cfg // { inherit name; }) enabledConfigs;
          res = toposort (a: b: builtins.elem a.name b.after) listConfigs;
        in
        res.result or (throw "Config has a cyclic dependency");

      packages = builtins.concatMap (c: c.plugins) configs;

      packdirFolder = "pack/nix-nvimconfig/start";
    in
    {
      packPath = vimFarm packdirFolder "packdir-start" packages;

      out =
        let
          # Strings are inline code. Everything else accepted by types.path
          # (paths, derivations, cleaned sources) is a file.
          vim2str = vim: if builtins.isString vim then vim else "source ${vim}";

          # ";" avoids ambiguity with a following line starting with "("
          lua2str = lua: if builtins.isString lua then lua else (luaFile lua).expr + ";";

          lspToLua =
            lsp:
            let
              onAttachExpr =
                if types.luaInline.check lsp.on_attach then
                  toLua lsp.on_attach
                else
                  toLua (luaFile lsp.on_attach);

              attachBody =
                (map (
                  m:
                  toLuaFn "vim.keymap.set" [
                    m.mode
                    m.lhs
                    m.rhs
                    (m.opts // { buffer = luaExpr "ev.buf"; })
                  ]
                ) lsp.keymaps)
                ++ lib.mapAttrsToList (k: v: "vim.bo[ev.buf][${toLua k}] = ${toLua v}") lsp.opts
                ++ optional (
                  lsp.on_attach != null
                ) "local client = vim.lsp.get_client_by_id(ev.data.client_id); if client then ${onAttachExpr}(client, ev.buf) end";
            in
            lib.mapAttrsToList (
              name: cfg:
              toLuaFn "vim.lsp.config" [
                name
                cfg
              ]
            ) lsp.configs
            ++ optional (attachBody != [ ]) (
              toLuaFn "vim.api.nvim_create_autocmd" [
                "LspAttach"
                {
                  callback = luaExpr ("function(ev)\n  " + builtins.concatStringsSep "\n  " attachBody + "\nend");
                }
              ]
            )
            ++ optional (lsp.enable != [ ]) (toLuaFn "vim.lsp.enable" [ lsp.enable ]);

          configToLua =
            c:
            [ "-- ${c.name} (${builtins.concatStringsSep " " (map (p: p.name) c.plugins)})" ]
            ++ lib.mapAttrsToList (
              k: v:
              toLuaFn "vim.api.nvim_set_var" [
                k
                v
              ]
            ) c.vars
            ++ (map (
              m:
              toLuaFn "vim.keymap.set" [
                m.mode
                m.lhs
                m.rhs
                m.opts
              ]
            ) c.keymaps)
            ++ lib.mapAttrsToList (k: v: "vim.opt[${toLua k}] = ${toLua v}") c.opts
            ++ (optional (c.setup != null) (
              toLuaFn "require'${
                if c.setup.modulePath != null then c.setup.modulePath else c.name
              }'.${c.setup.function}" [ c.setup.args ]
            ))
            ++ lspToLua c.lsp
            ++ (map lua2str c.lua)
            ++ (map (v: toLuaFn "vim.cmd" [ (vim2str v) ]) c.vim);

          init_lua = [
            "-- generated by nix2nvimrc"
          ]
          ++ optionals (packages != [ ]) [
            "vim.opt.packpath:append('${config.packPath}')"
            "vim.opt.runtimepath:append('${config.packPath}')"
          ]
          ++ builtins.concatMap (
            c:
            let
              lua = configToLua c;
            in
            if builtins.length lua <= 1 && c.plugins == [ ] then
              builtins.trace "Warning: configuration '${c.name}' has no configuration" [ ]
            else
              lua
          ) configs
          ++ [ "-- vim: set filetype=lua:" ];
        in
        builtins.concatStringsSep "\n" init_lua;

      opt = builtins.foldl' (a: b: a // b.opts) { } configs;
      var = builtins.foldl' (a: b: a // b.vars) { } configs;
      config = config.configs;

      _module.args.nix2nvimrc = { inherit luaExpr luaFile toKeymap; };
    };
}
