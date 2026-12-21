{ inputs, ... }: {
  flake.modules.homeManager.desktop =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      spicePkgs = inputs.spicetify.legacyPackages.${pkgs.stdenv.hostPlatform.system};

      # vicinae.nix reads the same file
      aria2Secret = "${config.xdg.stateHome}/aria2/rpc-secret";
      aria2Conf = pkgs.writeShellScript "aria2-conf" ''
        umask 077
        mkdir -p "$(dirname ${aria2Secret})"

        if [ ! -s ${aria2Secret} ]; then
          od -An -N32 -tx1 /dev/urandom | tr -d ' \n' > ${aria2Secret}
        fi

        {
          cat ${config.xdg.configFile."aria2/aria2.conf".source}
          printf 'rpc-secret=%s\n' "$(cat ${aria2Secret})"
        } > "$RUNTIME_DIRECTORY/aria2.conf"
      '';

      remmina = pkgs.remmina.overrideAttrs (old: {
        postPatch = (old.postPatch or "") + ''
          substituteInPlace src/remmina.c --replace-fail "remmina_info_schedule();" ""
        '';
      });

      ultralyticsTelemetryOff = pkgs.writeShellApplication {
        name = "ultralytics-telemetry-off";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.jq
        ];
        text = ''
          settings=$1

          if [ ! -f "$settings" ] || [ -L "$settings" ]; then
            exit 0
          fi

          if ! jq -e '.sync == true' "$settings" >/dev/null; then
            exit 0
          fi

          updated=$(mktemp "$settings.XXXXXXXX")
          trap 'rm -f -- "$updated"' EXIT
          jq '.sync = false' "$settings" > "$updated"
          chmod --reference="$settings" "$updated"
          mv -T -- "$updated" "$settings"
        '';
      };
    in
    {
      imports = [
        inputs.spicetify.homeManagerModules.spicetify
      ];

      programs = {
        chromium = {
          enable = true;
          package = pkgs.ungoogled-chromium;
        };

        obs-studio.enable = true;

        mpv = {
          enable = true;
          scripts = [ pkgs.mpvScripts.uosc ];
          config = {
            osc = false;
            border = false;
          };
        };

        yt-dlp = {
          enable = true;
          settings = {
            embed-metadata = true;
            embed-thumbnail = true;
            sponsorblock-mark = "all";
          };
        };

        satty = {
          enable = true;
          settings = {
            general = {
              # satty disables saving without it
              output-filename = "~/Pictures/satty-%Y-%m-%d_%H:%M:%S.png";
              actions-on-enter = [ "save-to-clipboard" ];
              early-exit = [ "all" ];
              copy-command = "wl-copy";
              initial-tool = "brush";
            };
            color-palette.palette = map (c: "${c}ff") [
              config.colors.red
              config.colors.peach
              config.colors.yellow
              config.colors.green
              config.colors.sky
              config.colors.accent
            ];
          };
        };

        prismlauncher = {
          enable = true;
          settings.ShowConsole = false;
        };

        # ships its own spotify, no pkgs.spotify alongside
        spicetify = {
          enable = true;
          theme = spicePkgs.themes.catppuccin;
          colorScheme = "mocha";
        };

        aria2 = {
          enable = true;
          systemd.enable = true;
          settings = {
            dir = "${config.home.homeDirectory}/Downloads";
            continue = true;
            max-connection-per-server = 16;
            min-split-size = "1M";
            split = 16;
          };
        };
      };

      # a top level browser navigation can call the rpc, the secret stays out of the store
      systemd.user.services.aria2.Service = {
        RuntimeDirectory = "aria2";
        ExecStartPre = aria2Conf;
        ExecStart = lib.mkForce "${lib.getExe config.programs.aria2.package} --enable-rpc --conf-path=%t/aria2/aria2.conf";
      };

      # catppuccin.obs installs the theme but does not select it
      home.activation.obsTheme = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        # obs rewrites it on exit, cannot be a store symlink
        obsIni="$HOME/.config/obs-studio/user.ini"

        if ! ${pkgs.crudini}/bin/crudini --get "$obsIni" Appearance Theme >/dev/null 2>&1; then
          run mkdir -p "$(dirname "$obsIni")"
          run ${pkgs.crudini}/bin/crudini --set "$obsIni" Appearance Theme com.obsproject.Catppuccin.Mocha
        fi
      '';

      services.awww.enable = true;

      home.activation.ultralyticsTelemetry = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        run ${lib.getExe ultralyticsTelemetryOff} ${lib.escapeShellArg "${toString config.xdg.configHome}/Ultralytics/settings.json"}
      '';

      xdg.configFile."KDE/UserFeedback.conf".text = ''
        [UserFeedback]
        Enabled=false
      '';

      catppuccin.mpv.enable = true;
      catppuccin.obs.enable = true;

      programs.zsh = {
        shellAliases = {
          open = "xdg-open";
          clip = "wl-copy --trim-newline";
          pwdc = "pwd | wl-copy --trim-newline";
          lcc = "fc -ln -1 | sed 's/^[[:space:]]*//' | wl-copy --trim-newline";
          dupe = "setsid wezterm start --cwd \"$(pwd)\"";
        };

        siteFunctions = {
          optimize-video = ''
            local input="$1"
            local output="''${input%.*}-optimized.mp4"
            ffmpeg -i "$input" -c:v libx264 -crf 23 -c:a aac -b:a 128k "$output"
          '';

          optimize-image = ''
            local input="$1"
            local ext="''${input##*.}"
            case "''${ext:l}" in
              png)
                pngquant --strip --force --output "''${input%.*}-optimized.png" "$input"
                ;;
              jpg|jpeg)
                magick "$input" -strip -quality 85 "''${input%.*}-optimized.jpg"
                ;;
              *)
                print -u2 "unsupported format: $ext"
                return 1
                ;;
            esac
          '';
        };
      };

      home.packages = with pkgs; [
        torsocks # routes a program through tor

        vlc
        ffmpeg
        gimp-with-plugins

        signal-desktop
        weechat # irc client

        libreoffice
        odt2txt
        kdePackages.kdenlive
        xournalpp # pdf annotation and handwriting

        imagemagick
        wl-clipboard # provides wl-copy and wl-paste
        pngquant # lossy png compression

        supertuxkart
        vinegar

        openconnect # cisco and juniper vpn client
        wireguard-tools
        remmina # remote desktop client for rdp vnc ssh

        ripdrag # drag and drop files from terminal to gui apps
        libnotify # notify-send for desktop notifications
        playerctl # mpris media player control, play pause next
        brightnessctl # screen brightness control
        bluetui # bluetooth tui manager
        wlctl # networkmanager tui for wifi, ethernet and vpn, waybar network click target
      ];
    };
}
