# nix-config

Specs and definitions for provisioning macOS and Linux machines in a few commands with the Nix package manager. On macOS, install upstream Nix and let nix-darwin manage it; on Linux, use NixOS.

## Prerequisites (macOS)

1. Install the developer tools:

   ```bash
   xcode-select --install
   ```

2. Install upstream Nix with the official multi-user installer:

   ```bash
   sh <(curl --proto '=https' --tlsv1.2 -L https://nixos.org/nix/install) --daemon
   ```

   Open a new terminal afterwards. This installer doesn't turn on flakes, so add `--extra-experimental-features 'nix-command flakes'` to `nix` commands until the first switch. After that, `hosts/darwin` turns them on.

   > [!NOTE]
   > **Why not Determinate's installer?** It now installs Determinate Nix, which manages its own daemon and `nix.conf`. That conflicts with `nix.enable = true` in `hosts/darwin`, which hands Nix to nix-darwin, and the first switch fails. If you want Determinate Nix anyway, set `nix.enable = false` in `hosts/darwin/default.nix`. Then also move the `nix.settings`, `nix.gc` and `nix.optimise` settings into Determinate's config, because nix-darwin ignores them when it doesn't manage Nix.

3. Clone this repo to `~/.config/nixc`, the path `nh` is configured to use.

## Identity and hosts

User identity and the list of machines are read from `identity.nix` in the private `secrets` repo:

```nix
{
  user  = "<username>";
  name  = "<git user.name>";
  email = "<git user.email>";

  darwinHosts = [ "<LocalHostName>" ]; # darwinConfigurations.<name>
  nixosHosts  = [ "<hostname>" ];      # nixosConfigurations.<name>
}
```

Each host's hostname is set to its name, so rebuilds need no target. Fetching the `secrets` input needs an SSH key that GitHub accepts. A new machine doesn't have one yet; see [Setup](#setup).

To override git settings on a single machine (for example, a work email), create an untracked `~/.config/git/local`:

```ini
[user]
  email = me@work.com
```

## Setup

A new machine has to read the private `secrets` repo before it has a key GitHub accepts. Its usual GitHub key (`id_github`) is itself an agenix secret. Two things make the first build work:

1. **A temporary [deploy key](#temporary-deploy-key)** lets it fetch the `secrets` repo.
2. **Registering its SSH host key first** lets agenix decrypt during the first build. agenix decrypts with `/etc/ssh/ssh_host_ed25519_key`, so the secrets have to be [re-encrypted for that key](#adding-a-machine) beforehand. The first build then installs `id_github` and, on NixOS, your login password, and you can delete the deploy key.

### Temporary deploy key

On the new machine, create a key for the user that runs the fetch. That's root on the NixOS installer (`sudo -i` first), or your own user otherwise:

```bash
ssh-keygen -t ed25519 -N '' -f ~/.ssh/id_ed25519
cat ~/.ssh/id_ed25519.pub
```

On GitHub, add it under `tonyage/secrets` → Settings → Deploy keys, with write access left off. That key can read only that one repo. Then check it, which also adds GitHub to `known_hosts`:

```bash
ssh -T git@github.com   # answer "yes"; it should greet you as tonyage/secrets
```

Delete the deploy key on GitHub once the machine has `~/.ssh/id_github`.

### New Mac

Pick a name from `darwinHosts` (or add one). The first switch sets the Mac's hostname to it.

1. Create a [temporary deploy key](#temporary-deploy-key) as your user.
2. [Register the Mac's host key](#adding-a-machine). Print it with `cat /etc/ssh/ssh_host_ed25519_key.pub`. If it's missing, create it with `sudo ssh-keygen -A`. You can skip this step, but agenix then logs an error on every switch until you do it.
3. Switch:

   ```bash
   cd ~/.config/nixc

   # Fetch inputs, including the private secrets repo, as your user; under sudo, root has no key
   nix --extra-experimental-features 'nix-command flakes' flake archive

   sudo nix --extra-experimental-features 'nix-command flakes' run nix-darwin -- switch --flake .#<host>
   ```

4. Delete the deploy key on GitHub.

### New NixOS machine

NixOS normally creates the host key on first boot, which is too late for agenix during the install. So you create it on the installer, register it, and have `disko-install` copy it into the new system.

1. Add the hostname to `nixosHosts` in `identity.nix` and push the secrets repo.
2. Boot the NixOS installer and become root with `sudo -i`.
3. Create the machine's host key. Also use it as root's GitHub key, so one key does both jobs:

   ```bash
   mkdir -p /root/hostkey /root/.ssh
   ssh-keygen -t ed25519 -N '' -f /root/hostkey/ssh_host_ed25519_key -C root@<host>
   cp /root/hostkey/ssh_host_ed25519_key /root/.ssh/id_ed25519
   cp /root/hostkey/ssh_host_ed25519_key.pub /root/.ssh/id_ed25519.pub
   ```

4. Copy the public key to your Mac without retyping it. Copying from the console tends to break the line. On the installer, let your GitHub keys log in, and start sshd:

   ```bash
   curl -fsSL https://github.com/tonyage.keys > /root/.ssh/authorized_keys
   systemctl start sshd
   ip -4 addr
   ```

   Then on the Mac:

   ```bash
   ssh root@<installer-ip> cat /root/hostkey/ssh_host_ed25519_key.pub | pbcopy
   ```

5. Add that key as a read-only deploy key on `tonyage/secrets` (see [Temporary deploy key](#temporary-deploy-key)), and check it on the installer with `ssh -T git@github.com`.
6. [Register the same key as the machine's host key](#adding-a-machine), including the rekey, `nix flake update secrets` here, and the push.
7. Find the disk to format by its size and model, then look up its stable by-id path. Short names like `/dev/sda` can change order between boots, especially with the USB stick plugged in. The USB stick is the one with the installer mounted:

   ```bash
   lsblk -o NAME,SIZE,MODEL,SERIAL,TYPE,MOUNTPOINTS
   ls -l /dev/disk/by-id/ | grep -v part
   ```

8. Install, replacing `<commit>`, `<host>` and `<disk-id>`. This wipes the disk without asking:

   ```bash
   nix --extra-experimental-features 'nix-command flakes' run github:nix-community/disko/latest#disko-install -- --flake github:tonyage/nixc/<commit>#<host> --disk vdb /dev/disk/by-id/<disk-id> --extra-files /root/hostkey/ssh_host_ed25519_key /etc/ssh/ssh_host_ed25519_key --extra-files /root/hostkey/ssh_host_ed25519_key.pub /etc/ssh/ssh_host_ed25519_key.pub
   ```

   - Use the full commit hash from step 6 (`git rev-parse HEAD`). Nix caches what `github:tonyage/nixc` points to for an hour, so without the hash a retry can install an older commit.
   - Keep it on one line. A broken `\` continuation makes the shell run `--flake` as its own command.
   - The `--` passes the remaining flags to disko-install instead of to `nix run`.
   - `vdb` is the disk's name in `modules/nixos/disk-config.nix`, not a device, so it stays as is.
   - `--extra-files` copies the host key in, keeping its permissions.

9. Delete the deploy key on GitHub, remove the USB stick and reboot. Log in with the password from `<user>-password.age`.
10. Clone this repo so `nh` can find it:

    ```bash
    git clone https://github.com/tonyage/nixc.git ~/.config/nixc
    ```

If you can't log in, boot the installer again and set the password by hand. With `mutableUsers` on, the password from the secret only applies when the user is first created:

```bash
sudo mount /dev/disk/by-partlabel/disk-vdb-root /mnt
sudo nixos-enter --root /mnt -c 'passwd <user>'
```

### Day to day

| Task                                 | macOS                                         | NixOS                                 |
| ------------------------------------ | --------------------------------------------- | ------------------------------------- |
| Rebuild and switch                   | `nh darwin switch`                            | `nh os switch`                        |
| Build only, to preview the diff      | `nh darwin build`                             | `nh os build`                         |
| Rebuild without nh                   | `sudo darwin-rebuild switch --flake .`        | `sudo nixos-rebuild switch --flake .` |
| List generations                     | `sudo darwin-rebuild --list-generations`      | `nh os info`                          |
| Roll back one generation             | `sudo darwin-rebuild --rollback`              | `nh os rollback`                      |
| Switch to a specific generation      | `sudo darwin-rebuild --switch-generation <N>` | `nh os rollback --to <N>`             |
| Delete old generations, keep 5       | `nh clean all --keep 5`                       | `nh clean all --keep 5`               |
| Delete generations older than 7 days | `nh clean all --keep-since 7d`                | `nh clean all --keep-since 7d`        |
| Update inputs                        | `nix flake update`                            | `nix flake update`                    |

`nh darwin` has no `info` or `rollback` (as of nh 4.4.2), so macOS uses `darwin-rebuild` for those. On macOS, `nix.gc` in `hosts/darwin` already deletes generations older than 3 days every Sunday. After changing `identity.nix`, run `nix flake update secrets`.

## Secret management

Secrets are encrypted with [agenix](https://github.com/ryantm/agenix) and stored as `.age` files in the private `secrets` repo:

- `modules/shared/secrets.nix` declares where each secret is installed.
- Every machine decrypts with its own SSH host key, `/etc/ssh/ssh_host_ed25519_key`.
- `agenix-rules.nix` in the secrets repo lists which keys can decrypt each secret.

The secrets:

- `github-ssh-key.age` is installed as `~/.ssh/id_github` on every machine.
- `<user>-password.age` holds your login password hash, used on NixOS only. Create or change it with:

  ```bash
  nix shell nixpkgs#openssl -c openssl passwd -6 | EDITOR='cp /dev/stdin' nix develop ~/.config/nixc -c agenix -e <user>-password.age
  ```

  NixOS only applies it when it creates the user. On an existing machine, change the password with `passwd`.

Run `agenix` from this repo's devShell, inside the secrets repo:

```bash
cd ~/git/personal/secrets

# Edit a secret (as someone who can decrypt it)
nix develop ~/.config/nixc -c agenix -e <name>.age

# Rekey every secret, decrypting with this machine's host key
sudo $(nix develop ~/.config/nixc -c which agenix) -r -i /etc/ssh/ssh_host_ed25519_key
```

### Adding a machine

Each secret is encrypted for a fixed list of public keys, read from `agenix-rules.nix` when the secret was encrypted. Adding a key to that file changes nothing until you rekey. `agenix -r` decrypts every secret with a key that can already open it, and re-encrypts it for the current list.

1. On the new machine, print its host key: `cat /etc/ssh/ssh_host_ed25519_key.pub`.
2. In `agenix-rules.nix` in the secrets repo, add the key and put it in `hosts`:

   ```nix
   <host> = "ssh-ed25519 AAAA...";
   hosts = [ corki cyclops <host> ];
   ```

3. Rekey from a machine that can already decrypt, using the rekey command above, then push the secrets repo:

   ```bash
   git commit -am "rekey for <host>" && git push
   ```

4. In this repo, run `nix flake update secrets`, then commit and push `flake.lock`.
5. Rebuild the new machine.

To remove a machine, delete its key from `hosts` and rekey. It still knows any secret it decrypted before, so if it was compromised, replace the secrets themselves.

### Adding a YubiKey

1. Run `age-plugin-yubikey` once to create an identity. It asks for your PIN and a touch.
2. Add the `age1yubikey1…` recipient from `age-plugin-yubikey --list` to `users` in `agenix-rules.nix`.
3. Rekey.

After that, you can edit secrets from any machine with the YubiKey plugged in.
