_: {
  flake.modules.nixos.llm =
    {
      lib,
      pkgs,
      ...
    }:
    let
      home = "/home/fbad/llm";
    in
    {
      services.udev.extraRules = ''
        SUBSYSTEM=="drm", KERNELS=="0000:03:00.0", KERNEL=="renderD*", TAG+="systemd", SYMLINK+="dri/arc-render"
      '';

      systemd.services.inferzero = {
        wantedBy = [ "multi-user.target" ];
        wants = [ "dev-dri-arc\\x2drender.device" ];
        after = [
          "network.target"
          "dev-dri-arc\\x2drender.device"
        ];

        path = [ pkgs.clinfo ];
        environment = {
          LD_LIBRARY_PATH = lib.makeLibraryPath [
            pkgs.stdenv.cc.cc.lib
            pkgs.level-zero
            pkgs.intel-compute-runtime
            pkgs.ocl-icd
          ];
          OCL_ICD_VENDORS = "${pkgs.intel-compute-runtime}/etc/OpenCL/vendors";
          VK_ICD_FILENAMES = "${pkgs.mesa}/share/vulkan/icd.d/intel_icd.x86_64.json";

          ARC_MTP_VOCAB = "32768";
          ARC_MOE_RL_GU = "4";
          ARC_MOE_RL_DN = "4";
          ARC_GDN_NORM_EPI = "1";
          ARC_GDN_CONV_EPI = "1";
        };

        serviceConfig = {
          User = "fbad";
          SupplementaryGroups = [
            "render"
            "video"
          ];

          WorkingDirectory = "${home}/inferzero-dl/inferzero-2026.12.07.10-fd1bdc97-linux-x64";
          ExecStart = lib.concatStringsSep " " [
            "${pkgs.util-linux}/bin/flock -n -F ${home}/gpu.lock"
            "./bin/serverz -m ${home}/models/qwen4-abl/Qwen4-35B-A3B-abliterated-UD-IQ4_XS-00001-of-00002.gguf"
            "--fast --mtp --copy-draft --ctx 131072 --session-cache-gb 8 --no-webui"
            "--alias qwen4-abliterated --host 127.0.0.1 --port 8090"
          ];
          Restart = "on-failure";
          RestartSec = 30;
          OOMScoreAdjust = 500;
        };
      };
    };
}
