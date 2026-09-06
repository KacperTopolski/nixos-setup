{
  inputs = {
    nixpkgs = {
        url = "github:NixOS/nixpkgs/nixos-25.05";
    };
    nixpkgs-25-11 = {
        url = "github:NixOS/nixpkgs/nixos-25.11";
    };
    home-manager = {
      url = "github:nix-community/home-manager/release-25.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    my-packages = {
        url = "github:KacperTopolski/nixos-packages";
        inputs.nixpkgs.follows = "nixpkgs";
    };

    llm-agents = {
      url = "github:numtide/llm-agents.nix/76e610601903fd31e82b996b28a49c6d1adb559c";
    };
  };

  outputs = inputs@{ self, nixpkgs, home-manager, ... }: {
    nixosConfigurations.nixos = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        (import ./configuration.nix inputs)
        home-manager.nixosModules.home-manager
        {
          home-manager = {
            useGlobalPkgs = true;
            useUserPackages = true;
            backupFileExtension = "backup";
            users.kacper = import ./configuration-home.nix;
          };
        }
      ];
    };
  };
}
