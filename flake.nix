{
  description = "Notification history viewer TUI with daemon";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs = { self, nixpkgs }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" ];
      eachSystem = f:
        nixpkgs.lib.foldl' nixpkgs.lib.recursiveUpdate { } (
          map (system: nixpkgs.lib.mapAttrs (_: value: { ${system} = value; }) (f system)) systems
        );
    in eachSystem (system: let
        pkgs = import nixpkgs { inherit system; };

        version = (pkgs.lib.importTOML ./Cargo.toml).workspace.package.version;

        commonArgs = {
          inherit version;
          cargoLock.lockFile = ./Cargo.lock;
          src = pkgs.lib.fileset.toSource {
            root = ./.;
            fileset = pkgs.lib.fileset.unions [
              ./Cargo.toml
              ./Cargo.lock
              ./crates
            ];
          };
        };

        notify-history = pkgs.rustPlatform.buildRustPackage (commonArgs // {
          pname = "notify-history";
          cargoBuildFlags = [ "--bin" "notify-history" ];
          cargoTestFlags = [ "--bin" "notify-history" ];

          postInstall = ''
            install -Dm644 \
              <($out/bin/notify-history --generate bash) \
              $out/share/bash-completion/completions/notify-history

            install -Dm644 \
              <($out/bin/notify-history --generate zsh) \
              $out/share/zsh/site-functions/_notify-history
          '';

          meta = {
            description = "Notification history viewer TUI";
            mainProgram = "notify-history";
          };
        });

        notify-history-ctl = pkgs.rustPlatform.buildRustPackage (commonArgs // {
          pname = "notify-history-ctl";
          cargoBuildFlags = [ "--bin" "notify-history-ctl" ];
          cargoTestFlags = [ "--bin" "notify-history-ctl" ];

          nativeBuildInputs = [ pkgs.makeWrapper ];

          postInstall = ''
            wrapProgram $out/bin/notify-history-ctl \
              --prefix PATH : ${pkgs.lib.makeBinPath [ pkgs.dbus ]}

            install -Dm644 \
              <($out/bin/notify-history-ctl --generate bash) \
              $out/share/bash-completion/completions/notify-history-ctl

            install -Dm644 \
              <($out/bin/notify-history-ctl --generate zsh) \
              $out/share/zsh/site-functions/_notify-history-ctl
          '';

          meta = {
            description = "Notification history daemon";
            mainProgram = "notify-history-ctl";
          };
        });
      in
      {
        formatter = pkgs.nixfmt-rfc-style;

        packages = {
          inherit notify-history notify-history-ctl;
          default = notify-history;
        };

        apps = {
          default = {
            type = "app";
            program = "${notify-history}/bin/notify-history";
          };
          notify-history = {
            type = "app";
            program = "${notify-history}/bin/notify-history";
          };
          notify-history-ctl = {
            type = "app";
            program = "${notify-history-ctl}/bin/notify-history-ctl";
          };
        };

        devShells.default = pkgs.mkShell {
          name = "notify-history-tui-dev";
          inputsFrom = [
            notify-history
            notify-history-ctl
          ];

          packages = with pkgs; [
            rust-analyzer
            clippy
            rustfmt
            pkg-config
            dbus
          ];

          RUST_BACKTRACE = "1";
          RUST_SRC_PATH = "${pkgs.rustPlatform.rustLibSrc}";

          shellHook = ''
            echo "notify-history-tui development shell"
            echo "Rust: $(rustc --version)"
            echo ""
            echo "  cargo build --release   build both binaries"
            echo "  cargo clippy            run linter"
            echo "  cargo test              run tests"
            echo ""
          '';
        };

        checks = {
          inherit notify-history notify-history-ctl;
        };
      }
    )
    // {
      nixosModules.default = import ./nix/module.nix;
      homeManagerModules.default = import ./nix/hm-module.nix;
    };
}
