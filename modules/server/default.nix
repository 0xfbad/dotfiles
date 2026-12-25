{ self, ... }: {
  flake.modules.nixos.server =
    { private, ... }:
    {
      imports = [
        private.shared
      ]
      ++ (with self.modules.nixos; [
        base
        lanzaboote
        serverBase
        serverConsole
        serverHome
        serverLuks
        serverRollback
        serverT3code
        serverWifiPin
      ]);
    };
}
