_: {
  flake.modules.nixos.serverConsole =
    { config, pkgs, ... }:
    {
      systemd.services."getty@tty1".enable = false;
      systemd.services."autovt@tty1".enable = false;

      systemd.services.atop-tty1 = {
        wantedBy = [ "multi-user.target" ];
        after = [ "systemd-user-sessions.service" ];
        conflicts = [ "getty@tty1.service" ];

        environment.TERM = "linux";
        serviceConfig = {
          ExecStart = pkgs.writeShellScript "atop-tty1" ''
            HOME=/nonexistent ${pkgs.util-linux}/bin/runuser -u nobody -- ${pkgs.atop}/bin/atop || true
            exec ${pkgs.util-linux}/bin/agetty --login-program ${config.services.getty.loginProgram} --noclear tty1 linux
          '';
          Type = "idle";
          Restart = "always";

          StandardInput = "tty";
          StandardOutput = "tty";
          TTYPath = "/dev/tty1";
          TTYReset = true;
          TTYVHangup = true;
          TTYVTDisallocate = true;
        };
      };
    };
}
