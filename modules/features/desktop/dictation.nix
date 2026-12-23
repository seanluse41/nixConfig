{ ... }:
{
  flake.nixosModules.dictation =
    { pkgs, ... }:
    {
      programs.ydotool.enable = true;
      users.users.sean.extraGroups = [ "input" "ydotool" ];
      environment.systemPackages = [ pkgs.cosmic-ext-applet-privacy-indicator ];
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
          hotkey.key = "RIGHTCTRL"; # push to talk
          audio.max_duration_secs = 120; # 2 minutes
          whisper = {
            model = "large-v3-turbo";
            language = [ "en" "ja" ];
          };
          output = {
            mode = "paste";
            driver_order = [ "ydotool" ];
            restore_clipboard = true;
            notification = {
              on_recording_start = false;
              on_recording_stop = false;
              on_transcription = false;
            };
          };
        };
      };
    };
}