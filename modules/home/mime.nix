_: {
  flake.modules.homeManager.mime =
    { pkgs, ... }:
    let
      ouch-open = pkgs.writeShellApplication {
        name = "ouch-open";
        runtimeInputs = [
          (pkgs.ouch.override { enableUnfree = true; }) # enableUnfree adds rar
        ]
        ++ (with pkgs; [
          libnotify
          coreutils
          gawk
        ]);
        text = ''
          archive="''${1:-}"
          if [ -z "$archive" ] || [ ! -f "$archive" ]; then
            notify-send -u critical "ouch-open" "Invalid file: $archive"
            exit 1
          fi

          dir="$(dirname "$archive")"
          base="$(basename "$archive")"
          cd "$dir"

          top_count=0
          if listing="$(ouch list --quiet "$archive" 2>/dev/null)"; then
            top_count="$(printf '%s\n' "$listing" \
              | awk -F'/' 'NF>0 && $1!="" {print $1}' \
              | sort -u \
              | wc -l)"
          fi

          err="$(mktemp)"
          trap 'rm -f "$err"' EXIT

          rc=0
          if [ "$top_count" = "1" ]; then
            ouch decompress --yes --here "$archive" 2>"$err" || rc=$?
          else
            ouch decompress --yes "$archive" 2>"$err" || rc=$?
          fi

          if [ "$rc" = "0" ]; then
            notify-send "Extracted" "$base"
          else
            notify-send -u critical "Extraction failed" "$(tail -c 500 "$err")"
          fi
        '';
      };

      archiveMimeTypes = [
        "application/zip"
        "application/x-zip-compressed"
        "application/x-tar"
        "application/x-compressed-tar"
        "application/x-bzip2-compressed-tar"
        "application/x-bzip-compressed-tar"
        "application/x-bzip3-compressed-tar"
        "application/x-xz-compressed-tar"
        "application/x-zstd-compressed-tar"
        "application/x-lzma-compressed-tar"
        "application/x-lzip-compressed-tar"
        "application/x-lz4-compressed-tar"
        "application/gzip"
        "application/x-gzip"
        "application/x-bzip"
        "application/x-bzip2"
        "application/x-bzip3"
        "application/x-xz"
        "application/x-lzma"
        "application/x-lzip"
        "application/zstd"
        "application/x-lz4"
        "application/x-7z-compressed"
        "application/vnd.rar"
        "application/x-rar"
        "application/x-rar-compressed"
      ];
    in
    {
      programs.imv.enable = true;

      programs.zathura = {
        enable = true;
        options = {
          selection-clipboard = "clipboard";
          guioptions = "";
        };
      };

      catppuccin.imv.enable = true;
      catppuccin.zathura.enable = true;

      home.packages = [ ouch-open ];

      xdg.desktopEntries.ouch-open = {
        name = "Ouch (Extract)";
        genericName = "Archive Extractor";
        comment = "Decompress archive with ouch";
        exec = "${ouch-open}/bin/ouch-open %f";
        icon = "package-x-generic";
        terminal = false;
        mimeType = archiveMimeTypes;
        categories = [
          "Utility"
          "Archiving"
        ];
        noDisplay = true;
      };

      xdg.terminal-exec = {
        enable = true;
        settings.default = [ "org.wezfurlong.wezterm.desktop" ];
      };

      xdg.mimeApps = {
        enable = true;
        defaultApplications = {
          "x-scheme-handler/http" = "firefox.desktop";
          "x-scheme-handler/https" = "firefox.desktop";
          "text/html" = "firefox.desktop";
          "application/xhtml+xml" = "firefox.desktop";
          "image/png" = "imv.desktop";
          "image/jpeg" = "imv.desktop";
          "image/gif" = "imv.desktop";
          "image/webp" = "imv.desktop";
          "image/bmp" = "imv.desktop";
          "image/tiff" = "imv.desktop";
          "image/svg+xml" = "imv.desktop";
          "image/avif" = "imv.desktop";
          "image/heif" = "imv.desktop";
          "image/jxl" = "imv.desktop";
          "application/pdf" = "org.pwmt.zathura.desktop";
          "text/plain" = "Helix.desktop";
          "text/markdown" = "Helix.desktop";
          "text/x-markdown" = "Helix.desktop";
        }
        // (builtins.listToAttrs (
          map (m: {
            name = m;
            value = "ouch-open.desktop";
          }) archiveMimeTypes
        ));
      };
    };
}
