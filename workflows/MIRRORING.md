# Mirroring Large Repositories in Forgejo

This workflow uses the local Forgejo instance (`http://orphee.forgejo`, stored on `/mnt/forgejo-data`) as a local pull mirror for large upstream repositories such as `llvm/llvm-project`, combined with Git `url.<base>.insteadOf` rewrites so projects on this machine clone from Forgejo automatically without re-downloading from the internet.

## 1. Forgejo Tuning (Already Configured)

`quadlets/forgejo.container` is tuned to handle multi-gigabyte repositories without OOMs or timeouts:

- `MemoryMax=8G` (up from `2G`) so `git index-pack` and `git gc` have headroom on large packfiles.
- Extended `[git.timeout]` values (encoded via Forgejo's `_0X2E_` dot escaping):
  - `MIGRATE=3600` (1 hour for initial mirror clone)
  - `MIRROR=1800`, `CLONE=1800`, `PULL=1800`, `GC=1800` (30 minutes each)
- `FORGEJO__mirror__ENABLED=true` and `FORGEJO__mirror__DEFAULT_INTERVAL=8h`.

Apply any changes to `quadlets/forgejo.container` with:

```bash
ansible-playbook playbook.yml
```

## 2. Create a Pull Mirror in Forgejo

1. **Create a `mirrors` organization** in Forgejo (`http://orphee.forgejo`) with **Public** visibility.
   - Keeping mirrors public on loopback allows `git clone`, submodules, and build tools (e.g., CMake `FetchContent`) to fetch locally without needing credentials.
2. **Add a mirrored repository**:
   - Click **+** -> **New Migration** -> **Git**.
   - **Migrate / Clone from URL**: `https://github.com/llvm/llvm-project.git`
   - **Owner**: `mirrors`
   - **Repository Name**: `llvm-project`
   - Check **This repository will be a mirror**.
   - Leave metadata options (Issues, Pull Requests, Wiki, Releases) unchecked to keep the mirror git-only and avoid GitHub API rate limits.
   - Click **Migrate Repository**.
3. **Sync cadence**:
   - Forgejo automatically fetches updates every `8h` by default.
   - To change the interval or trigger an immediate fetch, open the repo's **Settings -> Repository -> Mirror Settings** and click **Synchronize Now**.

## 3. Transparent Redirects on Your PC (`url.insteadOf`)

Add a rewrite block to `~/.gitconfig` for each mirrored repository:

```ini
[url "http://orphee.forgejo/mirrors/llvm-project.git"]
    insteadOf = https://github.com/llvm/llvm-project.git
    insteadOf = https://github.com/llvm/llvm-project
    insteadOf = git@github.com:llvm/llvm-project.git
```

Because Git matches the **longest** `insteadOf` prefix, listing both the `.git` and non-`.git` URLs ensures that `git clone https://github.com/llvm/llvm-project`, `.gitmodules` entries, and CMake `FetchContent` all resolve cleanly to `http://orphee.forgejo/mirrors/llvm-project.git`.

### Verify the Rewrite

Check that Git resolves the upstream URL against local Forgejo:

```bash
GIT_TRACE=1 git ls-remote https://github.com/llvm/llvm-project HEAD
```

You should see `http://orphee.forgejo/mirrors/llvm-project.git` in the trace output.

### Optional: Save Local Disk Space Across Checkouts

Even when cloning over loopback takes only seconds, each full checkout still writes its own `.git` objects and working tree on disk. When you don't need full history or separate clones:

- **Shallow clones** for build dependencies: `git clone --depth 1 https://github.com/llvm/llvm-project` (or `GIT_SHALLOW TRUE` in CMake `FetchContent`).
- **Worktrees** when working across multiple branches of the same repo: `git worktree add ../llvm-branch <branch>`.

## 4. Troubleshooting

- **Watch Forgejo mirror/migration logs**:
  ```bash
  journalctl --user -u forgejo.service -f
  ```
- **Check mirror storage usage**:
  ```bash
  df -h /mnt/forgejo-data
  ```
- **Confirm `app.ini` received the timeout settings**:
  ```bash
  podman exec forgejo grep -A 6 '^\[git\.timeout\]' /var/lib/gitea/custom/conf/app.ini
  ```
- **Note on pushing**: `insteadOf` rewrites both fetch and push URLs. That's ideal for read-only upstream mirrors like `llvm/llvm-project`; if you ever need to push to an upstream repo you've mirrored, use a separate remote or add a `pushInsteadOf` rule.
