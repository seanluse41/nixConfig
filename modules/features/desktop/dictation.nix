{ ... }:
{
  flake.nixosModules.dictation = {
    programs.ydotool.enable = true;
    users.users.sean.extraGroups = [ "input" "ydotool" ];
  };

  flake.homeModules.dictation =
    { pkgs, lib, ... }:
    {
      services.voxtype = {
        enable = true;
        package = pkgs.voxtype-vulkan;
        wayland.display = "wayland-1";
        loadModels = [ "large-v3-turbo" ];
        environment = {
          YDOTOOL_SOCKET = "/run/ydotoold/socket";
          PATH = lib.makeBinPath (with pkgs; [ coreutils which wl-clipboard ydotool ]);
        };
        settings = {
          hotkey.key = "RIGHTCTRL"; # hold to talk
          whisper = {
            model = "large-v3-turbo";
            language = [ "en" "ja" ];
          };
          output = {
            mode = "paste";
            driver_order = [ "ydotool" ];
            restore_clipboard = true;
          };
        };
      };
    };
}