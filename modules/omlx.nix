{ pkgs, ... }:
let
  home = "/Users/sam";
  logDir = "${home}/Library/Logs/omlx";
  # Address of the Mac on OrbStack's bridge (bridge100). The OrbStack VMs reach
  # it at this IP; loopback binds are not forwarded to them. Binding here keeps
  # the server off the LAN. If OrbStack isn't up yet at login the bind fails and
  # launchd's KeepAlive retries until it is.
  host = "192.168.139.3";
  port = "8000";
in
{
  # oMLX isn't in nixpkgs; the tap is pinned as a flake input (see flake.nix)
  # and registered through nix-homebrew.taps.
  homebrew.brews = [
    {
      name = "jundot/omlx/omlx";
      # with-custom-kernel: native Metal kernels (Qwen3.5/3.6/4); needs Xcode's
      #   Metal Toolchain.
      # with-grammar: xgrammar (+ torch, ~2GB). Qwen4-35B-A3B-oQ4e's remote-code
      #   tokenizer imports it, and transformers refuses to load without it.
      args = [ "with-custom-kernel" "with-grammar" ];
    }
  ];

  # Homebrew (7.0.15) mkpaths $HOMEBREW_PREFIX/libexec before every formula
  # post_install, but nix-homebrew leaves /opt/homebrew root-owned, so
  # post_install fails and omlx's xgrammar/custom-kernel rpath fixups never
  # run. Runs before the homebrew activation step.
  system.activationScripts.extraActivation.text = ''
    install -d -o sam -g admin -m 0775 /opt/homebrew/libexec
  '';

  # Hugging Face CLI (`hf`) for one-off model downloads into ~/.omlx/models.
  environment.systemPackages = [ pkgs.python3Packages.huggingface-hub ];

  # launchd won't create the parent directory of StandardOutPath.
  home-manager.users.sam.home.file."Library/Logs/omlx/.keep".text = "";

  # Use this agent rather than `brew services start omlx` / `omlx start`,
  # so there's only one supervisor. Reads ~/.omlx/settings.json (API key,
  # memory guard, model_settings.json for per-model options).
  launchd.user.agents.omlx = {
    serviceConfig = {
      ProgramArguments = [
        "/opt/homebrew/opt/omlx/bin/omlx"
        "serve"
        "--model-dir" "${home}/.omlx/models"
        "--host" host
        "--port" port
      ];
      EnvironmentVariables = {
        HOME = home;
        PATH = "/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin";
        # Same as the formula's service block: lets the dashboard restart work.
        OMLX_SUPERVISED = "launchd";
      };
      KeepAlive = true;
      RunAtLoad = true;
      ProcessType = "Interactive";
      StandardOutPath = "${logDir}/omlx.log";
      StandardErrorPath = "${logDir}/omlx.err.log";
    };
  };
}
