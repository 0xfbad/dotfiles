_: {
  flake.modules.nixos.nvr =
    {
      config,
      lib,
      pkgs,
      modulesPath,
      ...
    }:
    let
      ssd = pkgs.frigate.models.openvino.ssdlite_mobilenet_v2_coco;

      streams =
        lib.mapAttrs (
          name: _: "echo:${pkgs.coreutils}/bin/cat /run/credentials/go2rtc.service/${name}" # keeps camera passwords out of the store
        ) config.homelab.cameras
        // lib.mapAttrs' (
          name: _: lib.nameValuePair "${name}-remux" "ffmpeg:rtsp://127.0.0.1:8554/${name}#video=copy" # go2rtc drops single nal frames for browsers
        ) config.homelab.cameras;

      liveStreams = lib.concatMap (camera: lib.attrValues (camera.live.streams or { })) (
        lib.attrValues config.homelab.cameras
      );
    in
    {
      disabledModules = [ "services/video/frigate.nix" ]; # TEMP nixpkgs 23bf328 writes the upstream names without the frigate prefix, so no websocket is forwarded
      imports = [
        (builtins.toFile "frigate.nix" (
          builtins.replaceStrings [ "(mqtt_ws|jsmpeg|go2rtc)" ] [ "frigate-(mqtt-ws|jsmpeg|go2rtc)" ] (
            builtins.readFile (modulesPath + "/services/video/frigate.nix")
          )
        ))
      ];

      options.homelab.cameras = lib.mkOption {
        type = lib.types.attrsOf (pkgs.formats.yaml { }).type;
      };

      config = {
        services.go2rtc = {
          enable = true;

          settings = {
            api.listen = "127.0.0.1:1984";
            rtsp.listen = "127.0.0.1:8554";
            webrtc.listen = "127.0.0.1:8555";
            inherit streams;
            preload = lib.genAttrs liveStreams (_: "video"); # a cold remux starts too slow for the dashboard
          };
        };
        systemd.services.go2rtc.serviceConfig.LoadCredential = lib.mapAttrsToList (
          name: _: "${name}:/var/lib/camera/${name}.url"
        ) config.homelab.cameras;

        security.acme = {
          acceptTerms = true;
          defaults = {
            dnsProvider = "cloudflare";
            credentialFiles.CF_DNS_API_TOKEN_FILE = "/var/lib/cloudflare/dns-token";
          };
        };
        users.users.nginx.extraGroups = [ "acme" ];

        services.nginx.virtualHosts.frigate.onlySSL = true;

        services.frigate = {
          enable = true;
          hostname = "frigate";

          settings = {
            telemetry.version_check = false;
            go2rtc = { inherit streams; };

            auth = {
              session_length = 30 * 24 * 3600;
              refresh_time = 29 * 24 * 3600; # a visit only renews the session inside this window before it expires
            };

            ffmpeg = {
              input_args = "preset-rtsp-generic";
              output_args.record = "preset-record-generic";
            };

            record = {
              enabled = true;
              continuous.days = 7;
            };

            detectors.ov = {
              type = "openvino";
              device = "GPU";
            };

            model = {
              path = "${ssd.model}";
              labelmap_path = "${ssd.labelmap}";
              width = 300;
              height = 300;
              input_pixel_format = "bgr";
            };

            detect.enabled = true;

            objects.track = [
              "person"
              "car"
            ];

            review.alerts.labels = [ ];

            semantic_search.enabled = true;
            lpr = {
              enabled = true;
              device = "GPU";
            };

            cameras = lib.mapAttrs (
              name: camera:
              lib.recursiveUpdate camera {
                ffmpeg.inputs = [
                  {
                    path = "rtsp://127.0.0.1:8554/${name}";
                    roles = [
                      "record"
                      "detect"
                    ];
                  }
                ];
              }
            ) config.homelab.cameras;
          };
        };
      };
    };
}
