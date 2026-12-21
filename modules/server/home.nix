{ self, inputs, ... }: {
  flake.modules.nixos.serverHome =
    { pkgs, ... }:
    {
      imports = [ inputs.home-manager.nixosModules.home-manager ];

      home-manager = {
        useGlobalPkgs = true;
        useUserPackages = true;

        users.fbad = {
          imports = with self.modules.homeManager; [
            atuin
            bat
            catppuccin
            colors
            eza
            fzf
            shell-functions
            starship
            tealdeer
            terminal
            zoxide
            zsh
          ];

          home.stateVersion = "26.05";
          home.packages = [ pkgs.btop ];

          xdg.enable = true;
        };
      };
    };
}
