{ inputs, ... }:
{
  flake.homeModules.pengvln =
    { pkgs, ... }:
    {
      home.packages = [
        inputs.pengvln.packages.${pkgs.stdenv.hostPlatform.system}.default
      ];
    };
}