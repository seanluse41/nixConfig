{ self, inputs, ... }:
{
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];
  
  flake.nixosConfigurations.desktop = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    specialArgs.hostName = "desktop";
    modules = with self.nixosModules; [
      desktopConfig
      ccache
      inputs.home-manager.nixosModules.default
      {
        home-manager.extraSpecialArgs = {
          hostName = "desktop";
        };
        home-manager.users.sean.imports = with self.homeModules; [
          inputs.nix-index-database.homeModules.nix-index
          chromium
          bash
          vscode
          git
          radicle
          pengvln
          devPackages
          mpd
          ncmpcpp
          mpv
          mediaPackages
          communications
          emulators
          utils
          aws
          kintone
          ai
          blenderMcp
          mangohud
          claudeDesktop
          dictation
        ];
      }
    ];
  };
}