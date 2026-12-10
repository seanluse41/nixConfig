{
  network = {
    homeServer = "192.168.50.110";
    photoFrame = "immichFrame.local";
    piHole = "192.168.50.84";
    pi256 = "192.168.50.191";
    aiServer = "192.168.50.49";
  };

  ports = {
    udpReboot = 9999;
    ssh = 22;
    http = 80;
    https = 443;
    immich = 2283;
    immichFrame = 8080;
    copyparty = 3923;
    jellyfin = 8096;
    transmission = 9091;
    blenderMcp = 9191;
    uptimeKuma = 3001;
    openWebui = 3080;
  };

  user = "sean";

  # Models
  models = {
    # Qwen3.8 27B dense @ Q6: 22.9 GB
    qwen27b = "unsloth/Qwen3.8-27B-GGUF:Q6_K";
    # Qwen4 35B-A3B @ UD-Q4_K_M: 35.2 GB (MTP head built in)
    qwen435BA3B = "unsloth/Qwen4-35B-A3B-GGUF:UD-Q4_K_M";
    # Gemma 4 31B @ Q4_K_M: 18.3 GB
    gemma31b = "unsloth/gemma-4-31B-it-GGUF:Q4_K_M";
    # Gemma 4 26B-A4B with QAT and mtp enabled @ 14.2 GB
    gemma26b = "unsloth/gemma-4-26B-A4B-it-qat-GGUF:UD-Q4_K_XL";
  };
}