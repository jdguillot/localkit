{
  description = "Localkit - local control for PetKit devices (development environment)";

  inputs = {
    # devenv's tested nixpkgs snapshot (rolling, roughly unstable), served from
    # the devenv binary cache. Moving it is a routine `update-flake`, not a
    # project decision.
    nixpkgs.url = "github:cachix/devenv-nixpkgs/rolling";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    systems.url = "github:nix-systems/default";
    devenv = {
      url = "github:cachix/devenv";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Overridden with the checkout's path by .envrc, so devenv knows the
    # project root without reading $PWD during evaluation.
    devenv-root = {
      url = "file+file:///dev/null";
      flake = false;
    };
    # Not used directly: devenv's flake module builds container and process
    # outputs from them, and `nix flake show` / `nix flake check` evaluate those.
    mk-shell-bin.url = "github:rrbutani/nix-mk-shell-bin";
    nix2container = {
      url = "github:nlewo/nix2container";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  nixConfig = {
    extra-substituters = "https://devenv.cachix.org";
    extra-trusted-public-keys = "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw=";
  };

  outputs =
    {
      flake-parts,
      systems,
      devenv-root,
      ...
    }@inputs:
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        inputs.devenv.flakeModule
        inputs.treefmt-nix.flakeModule
      ];

      systems = import systems;

      perSystem =
        { pkgs, ... }:
        {
          # Only Nix files. The PHP, JS and shell sources belong to upstream:
          # reformatting them would turn every upstream merge into conflicts.
          # PHP you change is formatted with `fmt-php` (pint --dirty) instead.
          treefmt = {
            projectRootFile = "flake.nix";
            programs.nixfmt.enable = true;
          };

          devenv.shells.default = {
            imports = [ ./nix/devenv.nix ];

            devenv.root =
              let
                root = builtins.readFile devenv-root.outPath;
              in
              pkgs.lib.mkIf (root != "") root;
          };
        };
    };
}
