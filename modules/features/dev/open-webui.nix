# open-webui.nix — Open WebUI as a per-user launchd agent (home-manager, darwin)
{ ... }:
let
  consts = import ../../../consts.nix;
in
{
  flake.homeModules.openWebui =
    { config, pkgs, ... }:
    let
      dataDir = "${config.home.homeDirectory}/Library/Application Support/open-webui";
      logDir = "${config.home.homeDirectory}/Library/Logs";
      # Work vLLM endpoint (OpenAI-compatible, no auth)
      baseUrl = "https://ai4-api.dev.cybozu.xyz/v1";
      defaultModel = "unsloth/Qwen3.8-27B";
    in
    {
      home.packages = [ pkgs.open-webui ];

      launchd.agents.open-webui = {
        enable = true;
        config = {
          ProgramArguments = [
            "${pkgs.open-webui}/bin/open-webui"
            "serve"
            "--host"
            "127.0.0.1"
            "--port"
            (toString consts.ports.openWebui)
          ];
          EnvironmentVariables = {
            DATA_DIR = dataDir;
            OPENAI_API_BASE_URL = baseUrl;
            OPENAI_API_KEY = "none";
            DEFAULT_MODELS = defaultModel;
            ENABLE_OLLAMA_API = "False";
            # Single-user local instance: skip the login screen
            WEBUI_AUTH = "False";
            # No telemetry
            SCARF_NO_ANALYTICS = "true";
            DO_NOT_TRACK = "true";
            ANONYMIZED_TELEMETRY = "False";
          };
          RunAtLoad = true;
          KeepAlive = true;
          ProcessType = "Background";
          StandardOutPath = "${logDir}/open-webui.log";
          StandardErrorPath = "${logDir}/open-webui.log";
        };
      };
    };
}
