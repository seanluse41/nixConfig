{ inputs, ... }:
{
  flake.homeModules.claudeDesktop =
    { pkgs, ... }:
    {
      home.packages = [ inputs.claude-desktop.packages.${pkgs.system}.default ];
    };
}