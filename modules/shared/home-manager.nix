{
  colorscheme,
  pkgs,
  lib,
  identity,
  ...
}:
with colorscheme;
let
  inherit (identity) user name email;
  zshAliases = import ./config/zsh/aliases.nix { inherit lib; };
  main = ./config/p10k/main.zsh;
  tty = ./config/p10k/tty.zsh;
  pure = ./config/p10k/pure.zsh;
  repo =
    if pkgs.stdenv.hostPlatform.isDarwin then
      "/Users/${user}/.config/nixc"
    else
      "/home/${user}/.config/nixc";
  # wezterm = import ./shell/wezterm { inherit colorscheme config pkgs; };

  # The libgit2 fork behind powerlevel10k's gitstatusd fails to build with clang 23 (the macOS
  # stdenv), which makes -Wincompatible-pointer-types an error by default; it isn't cached for
  # aarch64-darwin either. Downgrade it back to a warning. Linux keeps the cached build.
  gitstatus =
    if !pkgs.stdenv.hostPlatform.isDarwin then
      pkgs.gitstatus
    else
      pkgs.gitstatus.overrideAttrs (old: {
        buildInputs = map (
          dep:
          if (dep.pname or "") == "romkatv_libgit2" then
            dep.overrideAttrs (prev: {
              env = (prev.env or { }) // {
                NIX_CFLAGS_COMPILE = toString [
                  (prev.env.NIX_CFLAGS_COMPILE or "")
                  "-Wno-error=incompatible-pointer-types"
                ];
              };
            })
          else
            dep
        ) old.buildInputs;
      });
  powerlevel10k = pkgs.zsh-powerlevel10k.override { inherit gitstatus; };
in
{
  # Rebuild helper: `nh darwin switch` / `nh os switch` show a package diff before switching
  nh = {
    enable = true;
    flake = repo;
    # macOS: weekly `nh clean user` keeps the last 3 user and home-manager generations (current
    # included). System generations stay on nix.gc in hosts/darwin. NixOS uses the system-wide
    # programs.nh.clean in hosts/nixos instead, which covers every profile.
    clean = {
      enable = pkgs.stdenv.hostPlatform.isDarwin;
      extraArgs = "--keep=3"; # one argv entry on macOS, so no space
    };
  };

  # Shared shell configuration
  fzf = {
    enable = true;
    enableZshIntegration = true;
    defaultCommand = "fd --type f --strip-cwd-prefix";
    fileWidget = {
      command = "fd --type f --strip-cwd-prefix --exclude .git";
      # Ctrl-T previews files with bat (dusk theme, line numbers); ctrl-/ toggles the preview
      options = [
        "--preview 'bat --color=always --style=numbers --line-range=:500 {}'"
        "--bind 'ctrl-/:toggle-preview'"
      ];
    };
    defaultOptions = [
      "--border"
      "--color fg:${normal.white},fg+:${normal.green},bg:${normal.black},bg+:${normal.black}"
      "--color hl:${normal.blue},hl+:${normal.cyan},info:${normal.yellow},prompt:${normal.red}"
      "--color spinner:${normal.blue},pointer:${normal.magenta},header:${normal.white}"
    ];
  };

  # inherit wezterm;

  bat = {
    enable = true;
    config = {
      theme = "dusk";
      pager = "less -FR";
      map-syntax = "*.keymap:C";
    };
    extraPackages = with pkgs.bat-extras; [
      batgrep
      batman
      batpipe
      batwatch
      prettybat
    ];
  };

  zoxide = {
    enable = true;
    enableZshIntegration = true;
    enableBashIntegration = false;
  };

  jq.enable = true;

  eza.enable = true;
  direnv.enable = true;
  direnv.nix-direnv.enable = true;

  zsh = {
    enable = true;
    defaultKeymap = "emacs";
    envExtra = "source $HOME/.zshenv-local";
    shellAliases = zshAliases.directory;
    siteFunctions = zshAliases.functions;
    autosuggestion = {
      enable = true;
      highlight = "fg=${gradients.dark.black15}";
      strategy = [
        "history"
        "completion"
      ];
    };
    enableCompletion = true;
    syntaxHighlighting.enable = true;
    sessionVariables = {
      EDITOR = "nvim";
      VISUAL = "nvim";
    };
    plugins = [
      {
        name = "powerlevel10k";
        src = powerlevel10k;
        file = "share/zsh-powerlevel10k/powerlevel10k.zsh-theme";
      }
      {
        name = "zsh-autopair";
        src = pkgs.zsh-autopair;
        file = "share/zsh/zsh-autopair/autopair.zsh";
      }
    ];
    initContent = lib.mkBefore ''
      if zmodload zsh/terminfo && (( terminfo[colors] >= 256 )); then
        if [ "''${TERM}" = "alacritty" ] || [ "''${TERMINAL_EMULATOR}" = "JetBrains-JediTerm" ] || [ "''${TERM_PROGRAM}" = "Apple_Terminal" ]; then
          source ${pure}
        else
          source ${main}
        fi
      else
        source ${tty}
      fi

      P10K_INSTANT_PROMPT="$XDG_CACHE_HOME/p10k-instant-prompt-''${(%):-%n}.zsh"
      [[ ! -r "$P10K_INSTANT_PROMPT" ]] || source "$P10K_INSTANT_PROMPT"
      fpath+=("/usr/share/zsh/site-functions")
      fpath+=("/opt/homebrew/share/zsh/site-functions")
      ${builtins.readFile ./config/zsh/utils.zsh}
      eval "$(zoxide init zsh)"
      eval "$(direnv hook zsh)"
    '';
  };

  delta = {
    enableGitIntegration = true;
    options = {
      features = "line-numbers decorations";
      decorations = {
        commit-style = "raw";
      };
      syntax-theme = "base16";
    };
  };

  git = {
    enable = true;
    ignores = [ "*.swp" ];
    # Untracked per-machine overrides (e.g. a work email); skipped by git if missing
    includes = [ { path = "~/.config/git/local"; } ];
    lfs = {
      enable = true;
    };
    settings = {
      alias = {
        ra = "rebase --abort";
        rc = "rebase --continue";
        ma = "merge --abort";
        mc = "merge --continue";
        plog = "log --all --decorate --oneline --graph";
      };
      user = {
        inherit email;
        inherit name;
      };
      init.defaultBranch = "main";
      core = {
        editor = "nvim";
        autocrlf = "input";
      };
      push.autoSetupRemote = true;
      pull.rebase = true;
      rebase.autoStash = true;
    };
  };

  ssh = {
    enable = true;
    enableDefaultConfig = false;
    # Untracked per-machine SSH settings (work hosts, jump boxes); ignored if missing
    includes = [ "~/.ssh/config_external" ];
    settings = {
      "github.com" = {
        identitiesOnly = true;
        identityFile = "~/.ssh/id_github"; # installed by agenix (modules/shared/secrets.nix)
      };
    };
  };
}
