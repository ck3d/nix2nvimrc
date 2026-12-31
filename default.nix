let
  inherit (builtins) elemAt;

  modules = pkgs: [
    { _module.args = { inherit pkgs; }; }
    ./module.nix
  ];
in
{
  inherit modules;

  luaExpr = expr: {
    _type = "lua-inline";
    inherit expr;
  };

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
