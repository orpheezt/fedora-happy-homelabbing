# HPC Cluster User Management & Workshop Sharing Guide

This cluster uses **Option A** for external access:
- **Tailscale** provides the private encrypted WireGuard tunnel (you share only `hpc-gateway`, and optionally `celestial-grafana`, via Tailscale single-machine sharing—no home router ports opened, no Tailscale ACL edits needed).
- **OpenSSH 10.2+** on `hpc-gateway:22` handles authentication using each user's SSH public key (`~/.ssh/authorized_keys` on NFS) with enforced **NIST FIPS 203 post-quantum hybrid key exchange** (`mlkem768x25519-sha256`).
- Every guest/workshop user is a **non-sudo** Linux account with a consistent UID/GID (`>= 2100`) across all 4 VMs, a private `/shared/workspaces/<user>` directory, and **Slurm `MaxTRES` / `MaxJobs` quotas** enforced by `slurmdbd`.

---

## 1. Share Access with a Single Friend

1. Ask your friend for their SSH public key (`~/.ssh/id_ed25519.pub`).
2. Provision their account and Slurm quota in one command:
   ```bash
   ./cluster/users add alice \
     --pubkey "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAA... alice@laptop" \
     --cpus 4 \
     --mem 4G \
     --max-jobs 4
   ```
   *(Or pass `--pubkey-file /path/to/alice.pub`. Re-running `add` on an existing user updates their SSH key and Slurm quotas idempotently.)*
3. In the [Tailscale Admin Console](https://login.tailscale.com/admin/machines), click **`hpc-gateway`** → **Share** and send them the invite link.
4. Send them their login command:
   ```bash
   ssh alice@hpc-gateway
   ```

---

## 2. Run a Workshop (Batch Provisioning)

1. Create a CSV file (`participants.csv`) with one `username,ssh_public_key` per line:
   ```csv
   # Workshop participants
   student01,ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAA... s1@uni.edu
   student02,ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAA... s2@uni.edu
   student03,ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAA... s3@uni.edu
   ```
2. Provision the entire cohort with per-user CPU/memory/job caps so no participant can starve the cluster:
   ```bash
   ./cluster/users workshop-init \
     --keys-file participants.csv \
     --cpus 2 \
     --mem 4G \
     --max-jobs 2
   ```
3. In the Tailscale Admin Console, share **`hpc-gateway`** with participants (you can generate a multi-use share link or invite them by email).
4. Verify everyone's accounts, quotas, and active jobs at any time:
   ```bash
   ./cluster/users list
   ```

---

## 3. Share the Read-Only Grafana Dashboard

Enable Grafana's built-in **Public Dashboard** for `HPC Cluster (Slurm)` in one command:

```bash
./cluster/users dashboard enable
```

This prints a read-only URL such as:
```text
https://celestial-grafana.encke-iguana.ts.net/public-dashboards/<token>
```

- Share **`celestial-grafana`** in the Tailscale Admin Console with your friend or workshop participants.
- Because `celestial-grafana` is only reachable over Tailscale, only people you shared that machine with can open the link—and they can **only** view the `HPC Cluster (Slurm)` dashboard read-only (no login, no Explore, no access to your other homelab dashboards).
- Check status or turn it off after the workshop:
  ```bash
  ./cluster/users dashboard status
  ./cluster/users dashboard disable
  ```

---

## 4. Revoke Access / Post-Workshop Cleanup

- Remove a single user (cancels active Slurm jobs, deletes Slurm accounting entry, removes Linux account on all 4 VMs):
  ```bash
  ./cluster/users remove alice --purge-home
  ```
  *(Omit `--purge-home` to keep `/home/alice` and `/shared/workspaces/alice` archived on `hpc-controller`.)*

- Clean up an entire workshop cohort by CSV or username prefix:
  ```bash
  ./cluster/users workshop-clean --keys-file participants.csv --purge-home
  # or:
  ./cluster/users workshop-clean --prefix student --purge-home
  ```

- Disable the Grafana public dashboard and remove the machine shares in the Tailscale Admin Console:
  ```bash
  ./cluster/users dashboard disable
  ```

---

## 5. Quickstart Snippet to Send Participants

```text
1. Accept the Tailscale share invite for `hpc-gateway` (and `celestial-grafana` for the live dashboard).
2. Connect via SSH:
     ssh <your-username>@hpc-gateway
3. Check cluster status & load software modules:
     sinfo
     module avail
     module load gcc openmpi
     uv --version
4. Your private shared workspace across all compute nodes is:
     /shared/workspaces/<your-username>
5. Submit a sample MPI job:
     cp /shared/examples/hello_mpi.c /shared/examples/test_mpi.sbatch /shared/workspaces/$USER/
     cd /shared/workspaces/$USER
     mpicc hello_mpi.c -o hello_mpi
     sbatch test_mpi.sbatch
     squeue
     sacct
```

---

## Security Notes
- **No `sudo`**: Users created by `./cluster/users` are never added to `sudo` and have locked passwords (`passwd -l`).
- **Private cluster network**: `hpc-controller`, `hpc-node01`, and `hpc-node02` are not on Tailscale and are unreachable from outside `hpc-gateway`.
- **Post-quantum SSH**: `hpc-gateway` enforces `mlkem768x25519-sha256` / `sntrup761x25519-sha512@openssh.com` (requires OpenSSH 9.0+; modern Linux, macOS 14+, and Windows 11 OpenSSH clients work out of the box).
