{ self, ... }: {
  flake.modules.nixos.canvas =
    { config, lib, ... }:
    {
      imports = [ self.modules.nixos.docker ];

      options.homelab.canvas.domain = lib.mkOption {
        type = lib.types.str;
      };

      config = {
        virtualisation.oci-containers.containers.canvas = {
          image = "ghcr.io/edulinq/lms-docker-canvas-base:0.0.6@sha256:e2d0929e957cd1fc5904c7e5302fab4a7865b0ee8301419a207db7ffdaaa2afa";

          volumes = [
            "canvas-pg:/var/lib/postgresql"
            "canvas-files:/work/canvas-source/tmp/files"
          ];

          entrypoint = "bash";
          cmd = [
            "-c"
            ''sed -i 's/domain: "localhost:3000"/domain: "${config.homelab.canvas.domain}"/' /work/canvas-source/config/domain.yml && exec /work/scripts/entrypoint.sh''
          ];
        };

        systemd.services.docker-canvas.preStop = lib.mkBefore "docker exec canvas service postgresql stop || true"; # the entrypoint ignores SIGTERM, docker stop would kill postgres mid write
      };
    };
}
