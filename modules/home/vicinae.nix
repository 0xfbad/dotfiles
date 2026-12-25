{ inputs, ... }: {
  flake.modules.homeManager.vicinae =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      c = config.colors;
      ext = inputs.vicinae-extensions.packages.${pkgs.stdenv.hostPlatform.system};
      mkRaycast = inputs.vicinae.lib.${pkgs.stdenv.hostPlatform.system}.mkRayCastExtension;
      raycastRev = "05f80223a5cad6e11c71878bf1888e5d44b36c7a";

      mocha.name = "catppuccin-mocha";
    in
    {
      imports = [
        inputs.vicinae.homeManagerModules.default
      ];

      programs.vicinae = {
        enable = true;
        systemd.enable = true;

        # only feeds the browser-extension provider, disabled below
        enableFirefoxIntegration = false;
        enableChromeIntegration = false;

        settings = {
          telemetry.system_info = false;
          launcher_window.clock.enabled = false;
          activate_on_single_click = true;
          pop_to_root_on_close = true;
          keybinding = "vim";

          # no setcap wrapper
          input_server.enabled = false;

          # crash loops without a pam unlocked keyring
          encrypt_sensitive_data = false;

          launcher_window = {
            size = {
              width = 1100;
              height = 650;
            };
            inherit (c) rounding;
          };

          theme = {
            light = mocha;
            dark = mocha;
          };

          providers = {
            clipboard.preferences.eraseOnStartup = true;

            files.preferences.excludedIndexingPaths = map (p: "${config.home.homeDirectory}/${p}") [
              ".claude"
              ".cache"
              ".mozilla"
              ".config/mozilla"
              ".config/t3code-v2"
              ".t3"
              ".codex"
              ".gemini"
              ".pi"
              ".zoom"
              ".var"
              ".local/state"
              ".local/share/Steam"
              ".local/share/bottles"
              ".local/share/uv"
              ".local/share/vinegar"
              "Projects"
              "competitions"
            ];

            wm.enabled = false;
            developer.enabled = false;
            browser-extension.enabled = false;

            "@sovereign/vicinae-extension-awww-switcher-0".preferences.wallpaperPath =
              "${config.home.homeDirectory}/dotfiles/wallpapers";

            "@vimtor/video-downloader".preferences = {
              ytdlPath = lib.getExe config.programs.yt-dlp.package;
              ffmpegPath = lib.getExe pkgs.ffmpeg;
              ffprobePath = lib.getExe' pkgs.ffmpeg "ffprobe";
            };

            core.entrypoints = {
              documentation.enabled = false;
              about.enabled = false;
              report-bug.enabled = false;
              sponsor.enabled = false;
              manage-fallback.enabled = false;
              list-extensions.enabled = false;
              oauth-token-store.enabled = false;
              open-config-file.enabled = false;
              open-default-config.enabled = false;
              inspect-local-storage.enabled = false;
              reload-scripts.enabled = false;
              prune-memory.enabled = false;
              search-builtin-icons.enabled = false;
              forget-telemetry.enabled = false;
            };
          };
        };

        extensions =
          map (n: ext.${n}) [
            "nix"
            "case-converter"
            "firefox"
            "number-converter"
            "keepassxc"
            "awww-switcher"
            "dashboard-icons"
            "niri"
            "it-tools"
          ]
          ++ [
            (mkRaycast {
              name = "tailwindcss";
              rev = raycastRev;
              hash = "sha256-56LjYVHPGUr+zVbZPuXhA5VqhTe86TWqFkV16bzTKDI=";
            })
            (mkRaycast {
              name = "todo-list";
              rev = raycastRev;
              hash = "sha256-4HbJUGhB6Yz7t/lF/saAuCOZg+pYE9S6+t3i0yPMXuM=";
            })
            (mkRaycast {
              name = "video-downloader";
              rev = "7f8b82064c55ccc810dc5cc153502b6c9ee653f8";
              hash = "sha256-2zQ/fzaceNRzLBtkQS0tDvIFm1Fobjh/gbHEfdPDWJc=";
              # a dep claims darwin and win32 only
              npmFlags = [ "--force" ];
            })
          ];

        themes.catppuccin-mocha = {
          meta = {
            version = 1;
            name = "Catppuccin Mocha";
            description = "Catppuccin mocha OLED with mauve accent";
            variant = "dark";
            inherits = "vicinae-dark";
          };
          colors = {
            core = {
              background = c.bg;
              foreground = c.text;
              secondary_background = c.mantle;
              border = c.surface0;
              inherit (c) accent;
            };
            accents = {
              inherit (c) blue;
              inherit (c) green;
              magenta = c.pink;
              orange = c.peach;
              purple = c.accent;
              inherit (c) red;
              inherit (c) yellow;
              cyan = c.teal;
            };
          };
        };
      };
    };
}
