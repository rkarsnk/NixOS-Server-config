{
  description = "nixserv host configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

    blueprint.url = "github:numtide/blueprint";
    blueprint.inputs.nixpkgs.follows = "nixpkgs";

    pve-podman.url = "github:rkarsnk/PVE-podman/main";
    pve-podman.inputs.nixpkgs.follows = "nixpkgs";


    commute2invoice.url = "github:rkarsnk/commute2invoice";
    commute2invoice.inputs.nixpkgs.follows = "nixpkgs";
    cmcut_app.url = "github:rkarsnk/cmcut_app";
    cmcut_app.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = inputs: inputs.blueprint { inherit inputs; };
}
