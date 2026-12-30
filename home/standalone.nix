# Standalone Home Manager configuration for non-NixOS Linux (e.g. Fedora).
# Shares dotfiles and shell config from ./default.nix, and decrypts the same
# secrets/secrets.yaml using sops-nix's Home Manager module instead of NixOS's
# system-level modules/secrets.
{ config, lib, pkgs, sops-nix, ... }:

let
  sshPublicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIO0eF5Cq8LZr6k5wCzNncsiuZ6ckOLzJOifICO7oPv4 mig";
  authorizedKeysFile = pkgs.writeText "authorized_keys" "${sshPublicKey}\n";
in
{
  imports = [
    ./default.nix
    sops-nix.homeManagerModules.sops
  ];

  # Let Home Manager manage itself and integrate with non-NixOS distros
  programs.home-manager.enable = true;
  targets.genericLinux.enable = true;

  # Preserve Fedora's /etc/bashrc (system aliases, completions, /etc/profile.d)
  # before home/default.nix sets PS1 and hooks direnv.
  programs.bash.bashrcExtra = ''
    if [ -f /etc/bashrc ]; then
      . /etc/bashrc
    fi
  '';

  # Decrypt user secrets via a user-readable age key (Home Manager cannot read
  # root's /etc/ssh/ssh_host_ed25519_key). Generate one on each Fedora box with:
  #   mkdir -p ~/.config/sops/age && nix shell nixpkgs#age -c age-keygen -o ~/.config/sops/age/keys.txt
  # then add its public key to .sops.yaml and run `sops updatekeys secrets/secrets.yaml`.
  sops = {
    age.keyFile = "${config.home.homeDirectory}/.config/sops/age/keys.txt";
    defaultSopsFile = ../secrets/secrets.yaml;
    defaultSopsFormat = "yaml";

    secrets.anthropic_auth_token = {};

    secrets.ssh_key = {
      path = "${config.home.homeDirectory}/.ssh/id_ed25519";
      mode = "0600";
    };
  };

  # Matching public key alongside the sops-managed private key
  home.file.".ssh/id_ed25519.pub".text = "${sshPublicKey}\n";

  # Write ~/.ssh/authorized_keys as a regular 0600 file rather than a
  # home.file symlink into /nix/store, so sshd can read it under Fedora's
  # enforcing SELinux policy (ssh_home_t).
  home.activation.sshAuthorizedKeys = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${pkgs.coreutils}/bin/install -d -m 700 "${config.home.homeDirectory}/.ssh"
    run ${pkgs.coreutils}/bin/install -m 600 ${authorizedKeysFile} "${config.home.homeDirectory}/.ssh/authorized_keys"
    if [ -e /sys/fs/selinux/enforce ]; then
      if [ -x /usr/bin/restorecon ]; then
        run /usr/bin/restorecon "${config.home.homeDirectory}/.ssh" "${config.home.homeDirectory}/.ssh/authorized_keys"
      elif [ -x /usr/sbin/restorecon ]; then
        run /usr/sbin/restorecon "${config.home.homeDirectory}/.ssh" "${config.home.homeDirectory}/.ssh/authorized_keys"
      fi
    fi
  '';
}
