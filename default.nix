let
  modules = pkgs: [
    { _module.args = { inherit pkgs; }; }
    ./module.nix
  ];
in
{
  inherit modules;

  toRc =
    pkgs: config:
    (pkgs.lib.evalModules {
      modules = modules pkgs ++ [ config ];
    }).config.out;
}
