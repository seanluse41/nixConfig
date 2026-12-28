# modules/features/services/blender-mcp.nix
{ ... }:
let
  consts = import ../../../consts.nix;
in
{
  flake.homeModules.blenderMcp =
    { pkgs, config, ... }:
    let
      home = config.home.homeDirectory;
      repo = "${home}/code/ai/blender_mcp";
      # one settings folder for every Blender version
      resources = "${home}/.config/blender/stable";
    in
    {
      home.sessionVariables.BLENDER_USER_RESOURCES = resources;
      systemd.user.sessionVariables.BLENDER_USER_RESOURCES = resources;

      # MCP add-on, linked from the same clone the server runs from
      home.file.".config/blender/stable/extensions/user_default/mcp".source =
        config.lib.file.mkOutOfStoreSymlink "${repo}/addon/blender_mcp_addon";

      systemd.user.services.blenderMcp = {
        Unit = {
          Description = "Blender MCP Server";
          After = [ "network.target" ];
        };
        Service = {
          ExecStart = "${pkgs.uv}/bin/uv --directory ${repo}/mcp run blender-mcp --transport http --port ${toString consts.ports.blenderMcp}";
          Restart = "on-failure";
          WorkingDirectory = repo;
          Environment = [ "UV_PYTHON=${pkgs.python3}/bin/python3" ];
        };
        Install = {
          WantedBy = [ "default.target" ];
        };
      };
    };
}