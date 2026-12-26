{ self, inputs, ... }: {
  flake.modules.nixos.iceboxConfiguration =
    {
      private,
      lib,
      modulesPath,
      ...
    }:
    {
      imports = [
        private.icebox
        self.modules.nixos.server
        (modulesPath + "/installer/scan/not-detected.nix")
        inputs.nixos-hardware.nixosModules.common-cpu-intel
        inputs.nixos-hardware.nixosModules.common-pc-ssd
      ];

      networking.hostName = "icebox";
      nixpkgs.hostPlatform = "x86_64-linux";

      boot.initrd.availableKernelModules = [
        "xhci_pci"
        "ehci_pci"
        "ahci"
        "nvme"
        "usbhid"
        "sd_mod"
      ];
      boot.initrd.luks.devices.cryptroot = {
        crypttabExtraOpts = lib.mkForce [ ];
        keyFileSize = 64;
        keyFileTimeout = 10;
      };

      boot.kernelParams = [
        "console=tty0"
        "console=ttyS1,115200n8"
      ];
      boot.kernelModules = [ "kvm-intel" ];

      system.stateVersion = "27.05";
    };
}
