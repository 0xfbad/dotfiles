{ self, ... }: {
  flake.modules.nixos.butterConfiguration =
    { private, ... }:
    {
      imports = [
        private.butter
      ]
      ++ (with self.modules.nixos; [
        server
        nuc
        router
        canvas
        lubelogger
        cameraWall
        nvr
      ]);

      networking.hostName = "butter";

      services.keepalived.vrrpInstances.lan.priority = 150;

      system.stateVersion = "24.11";
    };
}
