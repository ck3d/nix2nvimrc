let
  inherit (builtins) elemAt toJSON;

  modules = pkgs: [
    { _module.args = { inherit pkgs; }; }
    ./module.nix
  ];

  luaExpr = expr: {
    _type = "lua-inline";
    inherit expr;
  };

  luaFile = path: luaExpr "assert(loadfile(${toJSON "${path}"}))()";
in
{
  inherit modules luaExpr luaFile;

  toKeymap =
    def_opts: args:
    let
      at = elemAt args;
    in
    {
      mode = at 0;
      lhs = at 1;
      rhs = at 2;
      opts = def_opts // at 3;
    };

  toRc =
    pkgs: config:
    (pkgs.lib.evalModules {
      modules = modules pkgs ++ [ config ];
    }).config.out;
}
