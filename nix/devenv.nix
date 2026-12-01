# The devenv shell for Localkit, imported by flake.nix.
# Options: https://devenv.sh/reference/options/
{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) concatStringsSep mapAttrsToList;

  menuText = concatStringsSep "\n" (
    mapAttrsToList (name: script: "  ${name} - ${script.description}") (
      removeAttrs config.scripts [ "menu" ]
    )
  );
in
{
  name = "localkit";

  languages.php = {
    enable = true;
    # The runtime image is serversideup/php 8.4. nixpkgs' default extension
    # set already covers what the app and its tests need (pdo_sqlite, gd,
    # intl, bcmath, pcntl, sockets, zip); pcov adds coverage reports.
    # Built here rather than through devenv's `extensions`/`ini` options,
    # which only apply to the package devenv builds itself.
    package = pkgs.php84.buildEnv {
      extensions = { enabled, all }: enabled ++ [ all.pcov ];
      extraConfig = ''
        memory_limit = 512M
      '';
    };
  };

  languages.javascript = {
    enable = true;
    package = pkgs.nodejs_22;
    npm.enable = true;
  };

  packages = [
    # what the app shells out to, and device / broker debugging
    pkgs.ffmpeg-headless # camera thumbnails, live view, .ts -> .mp4 remux
    pkgs.inetutils # telnet, for the devices' root shell
    pkgs.mosquitto # mosquitto_sub / mosquitto_pub
    pkgs.openssl # inspecting and issuing the TLS certificates devices trust
    pkgs.sqlite # storage/database/*.sqlite

    # repo search and inspection, for people and coding agents alike
    pkgs.ast-grep
    pkgs.curl
    pkgs.fd
    pkgs.gh
    pkgs.git
    pkgs.jq
    pkgs.ripgrep
    pkgs.shellcheck
  ];

  scripts = {
    fmt-php = {
      description = "Format the PHP files you changed (pint --dirty, whole files: for upstream files prefer lint-php)";
      exec = ''vendor/bin/pint --dirty "$@"'';
    };
    lint-php = {
      description = "Check formatting of the PHP files you changed, without writing";
      exec = ''vendor/bin/pint --dirty --test "$@"'';
    };
    lint-sh = {
      description = "shellcheck the tracked shell scripts";
      exec = ''git ls-files -z '*.sh' | xargs -0 shellcheck "$@"'';
    };
    menu = {
      description = "List these commands";
      exec = ''
        cat <<'EOF'
        ${menuText}
        EOF
      '';
    };
    mqtt-watch = {
      description = "Follow localkit/# and homeassistant/# on a broker: mqtt-watch -h <host> [-u user -P pass]";
      exec = ''mosquitto_sub -v -t 'localkit/#' -t 'homeassistant/#' "$@"'';
    };
    rebuild-local = {
      description = "Rebuild the local integration branch from upstream/beta + local-branches.txt";
      exec = ''bash scripts/rebuild-local.sh "$@"'';
    };
    setup = {
      description = "Install PHP and JS dependencies from the lockfiles";
      exec = "composer install && npm ci";
    };
    tests = {
      description = "Run the PHPUnit suite (arguments go to phpunit); uses a throwaway APP_KEY if none is set";
      exec = ''APP_KEY="''${APP_KEY:-base64:$(php -r 'echo base64_encode(random_bytes(32));')}" php vendor/bin/phpunit "$@"'';
    };
    update-flake = {
      description = "Update the flake inputs (nixpkgs, devenv, ...)";
      exec = "nix flake update";
    };
  };

  enterShell = ''
    echo "🐾 localkit dev shell - run 'menu' to list commands"
  '';
}
