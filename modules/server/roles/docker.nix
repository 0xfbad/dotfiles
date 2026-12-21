_: {
  flake.modules.nixos.docker = {
    virtualisation.docker.enable = true;
    virtualisation.oci-containers.backend = "docker";
  };
}
