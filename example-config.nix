{
  pkgs,
  lib,
  nix2nvimrc,
  ...
}:
{
  configs = {
    treesitter = {
      plugins = [ pkgs.vimPlugins.nvim-treesitter ];
      setup.modulePath = "nvim-treesitter";
      lua = [
        ""
        # pcall: not every filetype has a parser
        "vim.api.nvim_create_autocmd('FileType', { callback = function(ev) pcall(vim.treesitter.start, ev.buf) end })"
        ./test/init.lua
        (pkgs.writeText "extra.lua" "vim.g.nix2nvimrc_lua_drv = 1")
      ];
    };
    telescope = {
      plugins = with pkgs.vimPlugins; [
        telescope-nvim
        plenary-nvim
        popup-nvim
      ];
      setup.args = { };
      keymaps = map (nix2nvimrc.toKeymap { silent = true; }) [
        [
          [
            "n"
            "v"
          ]
          "<Leader>y"
          "\"+y"
          { }
        ]
        [
          "n"
          "<space>ff"
          "<Cmd>Telescope find_files<CR>"
          { }
        ]
        [
          "n"
          "<space>fg"
          (nix2nvimrc.luaExpr "require'telescope.builtin'.live_grep")
          { }
        ]
      ];
    };
    lsp = {
      after = [ "telescope" ];
      plugins = [ pkgs.vimPlugins.nvim-lspconfig ];
      lsp = {
        configs = {
          "*" = {
            root_markers = [ ".git" ];
          };
          nixd = {
            cmd = [ "${pkgs.nixd}/bin/nixd" ];
            settings.nixd = ./test/nixd.lua;
          };
        };
        enable = [ "nixd" ];
        keymaps = map (nix2nvimrc.toKeymap { silent = true; }) [
          [
            "n"
            "gd"
            (nix2nvimrc.luaExpr "vim.lsp.buf.definition")
            { }
          ]
        ];
        on_attach = ./test/on_attach.lua;
      };
      vim = [
        ./test/init.vim
        (pkgs.writeText "extra.vim" "let g:nix2nvimrc_vim_drv = 1")
      ];
    };
    empty = { };
    plugin_only.plugins = [ pkgs.vimPlugins.vim-speeddating ];
  };
}
