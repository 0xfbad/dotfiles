{ self, ... }: {
  flake.modules.nixos.lubelogger =
    { pkgs, ... }:
    let
      network = "lubelogger-net";
      dataRoot = "/var/lib/lubelogger";
      secrets = "${dataRoot}/secrets";

      image = "ghcr.io/hargata/lubelogger:v1.7.5@sha256:cdfd841eea84b652cca5401dc7edfca9f400970ab472025246f92323b2ce36e1";
    in
    {
      imports = [ self.modules.nixos.docker ];

      systemd.tmpfiles.rules = [
        "d ${dataRoot} 0750 root root - -"
        "d ${dataRoot}/data 0750 root root - -" # the container writes to the mounts as root
        "d ${dataRoot}/keys 0750 root root - -"
        "d ${secrets} 0700 root root - -"
      ];

      systemd.services.lubelogger-prepare = {
        after = [ "docker.service" ];
        requires = [ "docker.service" ];
        wantedBy = [ "multi-user.target" ];

        path = [ pkgs.docker ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };

        script = ''
          docker network inspect ${network} >/dev/null 2>&1 \
            || docker network create ${network} # cloudflared needs a custom bridge to resolve lubelogger by name
        '';
      };

      virtualisation.oci-containers.containers.lubelogger = {
        inherit image;
        ports = [ "127.0.0.1:8081:8080" ];

        environment = {
          LC_ALL = "en_US.UTF-8";
          LANG = "en_US.UTF-8";
          "LOGGING__LOGLEVEL__DEFAULT" = "Error";

          LUBELOGGER_ALLOWED_FILE_EXTENSIONS = ".png,.jpg,.jpeg,.pdf";
          EnableAuth = "true";

          "MailConfig__EmailServer" = "smtp.resend.com";
          "MailConfig__Port" = "587";
          "MailConfig__Username" = "resend";
        };
        environmentFiles = [ "${secrets}/lubelogger.env" ]; # holds UserNameHash, UserPasswordHash and the resend api key as MailConfig__Password

        volumes = [
          "${dataRoot}/data:/App/data" # this version stores the database, uploads and serverConfig.json together
          "${dataRoot}/keys:/root/.aspnet/DataProtection-Keys"
        ];

        networks = [ network ];
        extraOptions = [ "--network-alias=lubelogger" ];
      };

      virtualisation.oci-containers.containers.cloudflared = {
        image = "cloudflare/cloudflared:2026.6.1@sha256:6d91c121b803126f7a5344005d17a9324788fc09d305b6e2560ec6040a7ae283";
        cmd = [
          "tunnel" # the image entrypoint supplies cloudflared --no-autoupdate
          "run"
        ];
        environmentFiles = [ "${secrets}/cloudflared.env" ]; # holds TUNNEL_TOKEN

        dependsOn = [ "lubelogger" ];
        networks = [ network ];
      };

      systemd.services.docker-lubelogger = {
        after = [ "lubelogger-prepare.service" ];
        requires = [ "lubelogger-prepare.service" ];
      };

      systemd.services.docker-cloudflared = {
        after = [ "lubelogger-prepare.service" ];
        requires = [ "lubelogger-prepare.service" ];
      };
    };
}
