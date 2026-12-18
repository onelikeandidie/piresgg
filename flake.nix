{
  description = "piresgg personal website and blog server";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];

      forAllSystems =
        f:
        nixpkgs.lib.genAttrs systems (
          system:
          f {
            inherit system;
            pkgs = import nixpkgs { inherit system; };
          }
        );

      nodeModulesFor =
        pkgs:
        pkgs.importNpmLock.buildNodeModules {
          npmRoot = ./server;
          nodejs = pkgs.nodejs;
        };

      packageFor =
        pkgs:
        let
          nodeModules = nodeModulesFor pkgs;
        in
        pkgs.rustPlatform.buildRustPackage {
          pname = "piresgg";
          version = "0.1.0";

          src = ./.;
          cargoLock.lockFile = ./Cargo.lock;

          nativeBuildInputs = [
            pkgs.makeWrapper
            pkgs.nodejs
            pkgs.pkg-config
          ];

          buildInputs = [
            pkgs.zstd
          ];

          postPatch = ''
            cp -r ${nodeModules}/node_modules server/node_modules
            chmod -R u+w server/node_modules
          '';

          doCheck = false;

          postInstall = ''
            mkdir -p $out/share/piresgg $out/libexec/piresgg
            cp -r server/public server/content server/frontend $out/share/piresgg/
            mv $out/bin/blog-server $out/libexec/piresgg/blog-server
            makeWrapper $out/libexec/piresgg/blog-server $out/bin/blog-server \
              --chdir "$out/share/piresgg"
          '';

          meta = {
            description = "Personal website and blog server";
            mainProgram = "blog-server";
            platforms = nixpkgs.lib.platforms.linux;
          };
        };
    in
    {
      packages = forAllSystems (
        { pkgs, ... }:
        let
          pkg = packageFor pkgs;
        in
        {
          piresgg = pkg;
          default = pkg;
        }
      );

      apps = forAllSystems (
        { system, ... }:
        let
          pkg = self.packages.${system}.default;
        in
        {
          default = {
            type = "app";
            program = "${pkg}/bin/${pkg.meta.mainProgram}";
          };
        }
      );

      devShells = forAllSystems (
        { pkgs, system, ... }: {
          default = pkgs.mkShell {
            inputsFrom = [ self.packages.${system}.default ];

            packages = [
              pkgs.rust-analyzer
              pkgs.cargo-watch
            ];

            shellHook = ''
              if [ ! -e server/node_modules ]; then
                ln -s ${nodeModulesFor pkgs}/node_modules server/node_modules
              fi
            '';
          };
        }
      );

      formatter = forAllSystems ({ pkgs, ... }: pkgs.nixfmt);
    };
}
