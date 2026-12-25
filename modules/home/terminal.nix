_: {
  flake.modules.homeManager.terminal =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      # enableUnfree adds rar
      ouchPkg = pkgs.ouch.override { enableUnfree = true; };

      sgr =
        hex:
        let
          ch = n: toString (lib.fromHexString (builtins.substring n 2 hex));
        in
        "38;2;${ch 1};${ch 3};${ch 5}";
    in
    {
      programs.broot.enable = true;

      programs.fastfetch = {
        enable = true;
        settings = {
          logo.padding.top = 1;
          display.color = {
            keys = config.colors.accent;
            title = config.colors.accent;
          };
          # a user config replaces the builtin module list, without this only the logo renders
          modules = [
            "title"
            "separator"
            "os"
            "host"
            "kernel"
            "uptime"
            "packages"
            "shell"
            "display"
            "de"
            "wm"
            "terminal"
            "terminalfont"
            "cpu"
            "gpu"
            "memory"
            "swap"
            "disk"
            "localip"
            "battery"
            "poweradapter"
            "locale"
            "break"
            "colors"
          ];
        };
      };

      programs.navi.enable = true;

      programs.numbat = {
        enable = true;
        settings = {
          intro-banner = "off";
          exchange-rates.fetching-policy = "on-first-use";
        };
      };

      programs.lazydocker = {
        enable = true;
        settings = {
          commandTemplates.dockerCompose = "docker compose";
          gui = {
            returnImmediately = true;
            theme.activeBorderColor = [
              "magenta"
              "bold"
            ];
          };
        };
      };

      programs.ripgrep = {
        enable = true;
        arguments = [
          "--smart-case"
          "--hidden"
          "--glob=!.git/"
          "--max-columns=150"
          "--max-columns-preview"
        ];
      };

      # hidden only reaches the alias, ignores is global
      programs.fd = {
        enable = true;
        hidden = true;
        ignores = [
          ".git/"
          "node_modules/"
          "result"
          "result-*"
        ];
      };

      programs.less = {
        enable = true;
        options = {
          RAW-CONTROL-CHARS = true;
          mouse = true;
          quit-if-one-screen = true;
        };
      };

      programs.jq = {
        enable = true;
        colors = {
          null = sgr config.colors.surface1;
          false = sgr config.colors.red;
          true = sgr config.colors.green;
          numbers = sgr config.colors.peach;
          strings = sgr config.colors.yellow;
          arrays = sgr config.colors.accent;
          objects = sgr config.colors.text;
          objectKeys = sgr config.colors.blue;
        };
      };

      home.packages = [
        ouchPkg # modern tar, zip, gzip, bzip2, rar and 7z, replaces individual compression tools
      ]
      ++ (with pkgs; [
        unzip # i like ouch, but its needed so agents have less of a fuss
        jnv # modern jq, tui where you build filters and see results live
        file # identifies file types by content, not extension
        socat # bidirectional data relay between streams, sockets, files
        psmisc # killall, fuser, pstree
        libqalculate # calculator with unit conversion and symbolic math
        nix-output-monitor # nom, tree view of nix build progress
        csvlens # like less but for csv, aligned columns, filtering, search
        wiki-tui # wikipedia in your terminal, fuzzy search, section jumping
        circumflex # hacker news tui, reader mode extracts article text, threaded comments

        sd # modern sed, rust regex syntax, -F for literal strings
        procs # modern ps, tree view, ports per process, docker container names
        q # modern dig, doh, dot and doq support, json and table output
        duf # modern df, tables grouped by device type
        viddy # modern watch, highlights diffs between runs, scrollable history
        choose # modern cut and awk, simple field selection, negative indexing

        mdcat # renders markdown in terminal with images and links
        pdfgrep # grep through pdf files
        poppler-utils # pdftotext, pdfinfo, pdfunite, pdftoppm
        resvg # svg renderer, converts svg to png
        magic-wormhole # send files between computers with a single use code
        rsync # incremental transfers that keep layout, the sff function needs it
        dua # modern du, interactive tui, parallel scanning
        fclones # finds duplicate files, hashes progressively to skip full reads
        rip2 # modern rm, moves to graveyard with undo support

        dnsutils # dig, nslookup, nsupdate
        mtr # traceroute and ping combined, runs continuously
        rdap # modern whois, structured queries via the rdap protocol
        lsof # lists open files, finds what uses a port
        sshfs # mount remote directories over ssh as local folders
        trippy # modern traceroute, live latency graphs per hop
        bandwhich # shows bandwidth usage per process and per connection
        xh # modern httpie, highlighted responses, sessions
        gping # modern ping, live line graph, multiple hosts on same chart
        miniserve # modern python -m http.server, file upload, auth, tls, qr code

        gum # charm shell scripting toolkit, interactive prompts and spinners
        lazyjournal # tui for browsing journalctl, docker logs, and plain log files
        process-compose # like docker-compose for bare processes, yaml config, tui
        tailspin # pipe any log through tspin, highlights dates, ips, uuids and severity
        watchexec # modern entr, file watcher that ignores .git, coalesces events

        cowsay # ascii art cow says your message
        glow # renders markdown in the terminal with a file browser tui
        charm-freeze # generates png or svg screenshots of code or terminal output
      ]);
    };
}
