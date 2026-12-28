{ inputs, ... }:
{
  flake.homeModules.pengvln =
    { pkgs, ... }:
    {
      home.packages = [
        inputs.redacted.pengvln.${pkgs.stdenv.hostPlatform.system}.default
      ];
    };
}
