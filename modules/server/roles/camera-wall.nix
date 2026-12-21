_: {
  flake.modules.nixos.cameraWall =
    { pkgs, ... }:
    let
      hud = pkgs.writeTextDir "hud.lua" (builtins.readFile ./assets/hud.lua); # a store hash in the script name breaks the mpv log filter

      logo = pkgs.runCommand "logo.bgra" { } ''
        ${pkgs.ffmpeg}/bin/ffmpeg -v error -i ${./assets/logo.png} -vf scale=264:64,format=gbrap,premultiply=inplace=1,format=bgra -f rawvideo $out
      '';

      sensors = pkgs.writeShellScript "sensors" ''
        sensor() {
          id=$1
          shift

          player=(
            ${pkgs.mpv}/bin/mpv --idle --force-window --auto-window-resize=no --no-osc --no-audio --msg-level=all=no,vd=warn,hud=warn
            --profile=low-latency --demuxer-lavf-probe-info=auto --hwdec=vaapi
            --no-correct-pts # camera timestamps jump 600 ms every 10 seconds
            --wayland-app-id="sensor-$id" --script=${hud}/hud.lua
            --script-opts="hud-name=SENSOR ''${id^^},hud-url=rtsp://127.0.0.1:8554/sensor-$id,hud-curl=${pkgs.curl}/bin/curl"
          )

          "''${player[@]}" "$@" &
        }

        sensor a --video-crop=2592x1458+0+243 --script-opts-append=hud-panel=yes --script-opts-append=hud-logo=${logo}
        sensor b --video-crop=1760x990+80+90 --geometry=739x416 --hwdec=no # vaapi smears the truncated daytime keyframes of these two cameras
        sensor c --video-crop=1760x990+80+90 --geometry=739x416 --hwdec=no

        wait -n
        ${pkgs.sway}/bin/swaymsg exit
      '';

      layout = pkgs.writeText "sway-config" ''
        default_border none
        default_floating_border none

        for_window [app_id="sensor-[bc]"] floating enable
        for_window [app_id="sensor-b"] move absolute position 1181 664
        for_window [app_id="sensor-c"] move absolute position 0 664

        exec ${sensors}
      '';
    in
    {
      systemd.services.atop-tty1.enable = false;

      hardware.graphics.extraPackages = [ pkgs.intel-media-driver ];

      fonts.packages = [ pkgs.b612 ];

      systemd.tmpfiles.rules = [ "d /var/lib/camera 0700 fbad - -" ];

      services.cage = {
        enable = true;
        user = "fbad";
        program = pkgs.writeShellScript "wall" ''
          exec ${pkgs.sway}/bin/sway --config ${layout} # cage only shows one window
        '';
      };

      systemd.services.cage-tty1.serviceConfig = {
        Restart = "always";
        RestartSec = 5;
      };
    };
}
