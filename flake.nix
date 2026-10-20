{
  description = "TOMORO";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";

    os.url = "./os";
    os.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { self, nixpkgs, flake-utils, os }:
    let
      mkAppliance = slot: nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        specialArgs = { inherit slot; };
        modules = [ os.inputs.disko.nixosModules.disko ./os/hosts/appliance ];
      };
    in
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
      in
      {
        devShells.default = pkgs.mkShell {
          packages = [
            pkgs.cargo
            pkgs.rustc
            pkgs.rust-analyzer
          ];
        };

        packages = {
          launcher = pkgs.callPackage ./launcher { };
          platform = pkgs.callPackage ./platform { };
        };
      }
    ) // {
      nixosConfigurations = {
        # Build from the repository root so launcher/backend/platform sources
        # remain inside the flake source boundary.
        appliance = mkAppliance "a";
        appliance-a = mkAppliance "a";
        appliance-b = mkAppliance "b";
        iso = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          specialArgs = { inherit self; };
          modules = [ ./os/hosts/iso ];
        };
        vm = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          modules = [ ./os/hosts/vm ];
        };
      };
    };
}
