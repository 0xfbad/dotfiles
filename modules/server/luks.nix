_: {
  flake.modules.nixos.serverLuks = {
    boot.initrd.luks.devices.cryptroot = {
      allowDiscards = true;
      bypassWorkqueues = true;
      crypttabExtraOpts = [ "tpm2-device=auto" ];
    };
    fileSystems."/".device = "/dev/mapper/cryptroot";
  };
}
