{ self, ... }: {
  flake.modules.nixos.toastConfiguration =
    { private, ... }:
    {
      imports = [
        private.toast
      ]
      ++ (with self.modules.nixos; [
        server
        nuc
        router
        llm
      ]);

      networking.hostName = "toast";

      services.keepalived.vrrpInstances.lan.priority = 100;

      system.stateVersion = "26.05";
    };
}
