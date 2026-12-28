# PST Deployments

This directory holds the local git checkouts that `../deploy.sh` builds,
syncs, and publishes to the project's two GitHub-Pages test websites, plus
the scripts it uses to deploy to the real `pst-server` Apache box. It
documents what each target is, how to deploy to it, and the configuration
details that matter if something looks broken.

Source of truth for all of this is `../deploy.sh` itself — if anything
below ever looks out of date, the script wins.

## At a glance

| | `auto-test` | `manual-test` | `pst-server` |
|---|---|---|---|
| What it is | GitHub Pages | GitHub Pages | Real Apache box (`transit.ce.unlv.edu`, SSH alias `pst-server`) |
| Website | https://pst-auto-test.edum8.us/ | https://pst-test.edum8.us/ | https://www.trc.unlv.edu/pst/ |
| Deploy command | `./deploy.sh auto-test "message"` | `./deploy.sh manual-test "message"` | `./deploy.sh pst-server "message"` |
| Rollback command | — (re-deploy an older commit) | — (re-deploy an older commit) | `./deploy.sh pst-server-rollback <release-name>` |
| Base href | `/` | `/` | `/pst/` |
| Requires a password prompt? | No | No | Yes — one `sudo` prompt per deploy/rollback, via `ssh -t` |
| GitHub history repo | `pst-auto-test-site` (is the deploy target) | `pst-test-site` (is the deploy target) | [`project-scoping-tool/pst-server`](https://github.com/project-scoping-tool/pst-server) (history mirror only — never serves anything) |

Both GitHub-Pages sites also have a `production` branch in their repo.
**`deploy.sh` never touches it** — every build/commit/push only ever
happens on `main`. `pst-server`'s repo is a plain history mirror, not a
deployment target — see its own section below for what that means.

## Deploying

```bash
cd /Users/metehanzorluoglu/decision_support_tool_clone/decision_support_tool

./deploy.sh auto-test "Deploy message here"
./deploy.sh manual-test "Deploy message here"
```

A commit message is required for both — there's no default. Each run:

1. Verifies the target checkout: remote URL matches, on branch `main`,
   working tree clean, **and in sync with `origin/main`** (the script
   `git fetch`es first and refuses to build if the local checkout is
   behind — it never pulls/merges/rebases automatically).
2. Builds the current Flutter source (`flutter build web --release`,
   with the right `--base-href`, output redirected away from
   `flutter/decision_support_tool/build/` so a plain build never
   collides with anything here).
3. Validates the build (`index.html`, `404.html`, `main.dart.js`,
   `flutter_bootstrap.js`, `flutter_service_worker.js`, `manifest.json`,
   `canvaskit/`, `assets/` all present; base href correctly substituted).
4. Syncs the build into the checkout's working tree (`rsync --delete`,
   `.git` excluded/untouched).
5. Re-writes the `CNAME` file (see below) — this has to happen *after*
   step 4, since `rsync --delete` would otherwise remove it.
6. `git add -A` / `git commit` / `git push origin main` — but only if
   something actually changed; a no-op build is reported and skipped,
   not committed.

If any step fails, the script stops immediately (`set -euo pipefail`) —
nothing partial gets committed or pushed.

## `manual-test` must be cloned once, by hand

`pst-auto-test-site` starts out empty, so `deploy.sh` clones it
automatically the first time. `pst-test-site` already carries real
deployment history, so the script deliberately will **not** clone it for
you — if `deploy/manual-test-site/` doesn't exist, `./deploy.sh
manual-test` just prints the exact command and stops:

```bash
git clone https://github.com/project-scoping-tool/pst-test-site.git deploy/manual-test-site
```

## Custom domains and the `CNAME` file

Both sites are served from custom domains at the repo root, not the
default GitHub Pages project-page URL:

- `pst-auto-test.edum8.us` → `pst-auto-test-site`
- `pst-test.edum8.us` → `pst-test-site`

That's *why* `AUTO_TEST_BASE_HREF`/`MANUAL_TEST_BASE_HREF` in `deploy.sh`
are both `"/"` — if either ever read `"/pst-auto-test-site/"` (the
default project-page path) while serving from the custom domain root,
every asset request 404s and the site shows a blank white screen. This
exact bug happened once on `auto-test` — see git history for the
"Fix custom domain base-href and restore CNAME" commit if you want the
full story.

The `CNAME` file (containing just the domain name) is what tells GitHub
Pages which custom domain to serve. It is **not** something
`flutter build web` produces, so `deploy.sh` writes it explicitly after
every sync, in both `cmd_auto_test` and `cmd_manual_test` — this makes it
self-healing even though `rsync --delete` would otherwise strip it on
every single deploy.

`pst-test.edum8.us` additionally sits behind Cloudflare Access (a login
wall) — that's DNS/Cloudflare-side configuration, unrelated to anything
in this repo or `deploy.sh`.

## If a deploy refuses to run

- **"is not a git checkout"** — `deploy/manual-test-site` is missing;
  clone it (see above).
- **"origin ... does not match expected"** / **"is on branch ... expected
  'main'"** — the checkout is pointed at the wrong repo/branch. Fix it
  yourself; the script will never switch branches or remotes for you.
- **"already has uncommitted changes"** — resolve/commit/stash those
  yourself first; the script refuses to build on top of a dirty tree.
- **"is out of sync with origin/main"** — someone (or something) pushed
  directly to the deploy repo (e.g. via GitHub's web UI) since your last
  deploy. Sync it yourself:
  ```bash
  cd deploy/auto-test-site      # or deploy/manual-test-site
  git pull --ff-only
  ```
  then re-run `./deploy.sh ...`.

## After the first deploy to a new repo

`deploy.sh` never configures GitHub Pages, Cloudflare, or DNS itself —
only the build and the git push. For a brand-new target repo, enable
Pages yourself once (Settings → Pages → source = `main` branch, root)
before the custom domain will work.

## `pst-server` — a real Apache box, not GitHub Pages

`https://www.trc.unlv.edu/pst/` is served by a single Apache vhost on
`transit.ce.unlv.edu` (SSH alias `pst-server`, `ServerName
transit.ce.unlv.edu` / `ServerAlias www.trc.unlv.edu`) whose
`DocumentRoot` is `/var/www/html`. That same directory also holds the
unrelated TRC homepage (`index.html`, `img/`) and another project,
`ots/` — `pst/` is just one subdirectory among siblings, and `deploy.sh`
never touches the other two. There is no GitHub Pages / webhook
auto-deploy here, so `deploy.sh` does the file transfer itself over SSH —
the only thing GitHub is used for on this target is the browsable history
mirror described below, not serving anything.

### Server directory structure

```
/var/www/html/                     (Apache DocumentRoot)
├── index.html, img/                ← TRC homepage — never touched
├── ots/                            ← unrelated project — never touched
└── pst  →  symlink to one of the release dirs below

/var/www/pst_releases/              (outside the DocumentRoot — never
│                                     web-accessible)
├── 000-original-live/              ← exact pre-migration content,
│                                      kept forever as a rollback target
├── <timestamp>/                    ← one directory per deploy, e.g.
│                                      20261223-153000/
├── deploy.log                      ← one line per deploy/rollback
└── ...

/home/metehan/pst-deploy-staging/<release>/   ← transient rsync landing
                                                 spot, owned by the
                                                 deploying user, deleted
                                                 by promote.sh once
                                                 promoted

/var/backups/pst-pre-symlink-<timestamp>.tar.gz   ← independent tarball
                                                      backup taken before
                                                      the one-time
                                                      migration, kept
                                                      indefinitely
```

`Options FollowSymLinks` is already enabled globally for `/var/www/` in
`apache2.conf`, so Apache follows the `pst` symlink with no config
change. No server permissions, sudoers, or Apache config were changed to
support any of this.

### Deploying

```bash
./deploy.sh pst-server "Deploy message here"
```

1. Builds locally with `--base-href "/pst/"` (not `"/"` — this is a
   subdirectory of an existing site, not a custom-domain root).
2. `rsync`s the build to `/home/metehan/pst-deploy-staging/<release>/` on
   the server (plain SSH key auth, no sudo needed — that directory is
   owned by the deploying user).
3. Copies `deploy/pst-server-scripts/promote.sh` to the server and runs
   it via `ssh -t pst-server "sudo bash ..."`. **This is the one
   privileged step, and it will prompt you for your `sudo` password,
   interactively, every single time** — `-t` is what makes that possible
   over a scripted SSH command; the password is never stored anywhere
   (not in the script, not on disk, not cached by `deploy.sh`). It copies
   the staged build into `/var/www/pst_releases/<release>/` and
   atomically re-points the `/var/www/html/pst` symlink at it (`ln -s` +
   `mv -T`, a single rename — never a window where the live site is
   half-updated). The live site is now fully deployed.
4. Only after that promote succeeds: syncs the same build into
   `deploy/pst-server-site/` (auto-cloned from
   [`project-scoping-tool/pst-server`](https://github.com/project-scoping-tool/pst-server)
   the first time, exactly like `auto-test`'s empty repo) and commits +
   pushes it — see **GitHub history mirror** below. If this step fails
   (e.g. no network to GitHub), the live deploy from step 3 has already
   succeeded and is unaffected; just re-run `./deploy.sh pst-server
   "..."` once the push can go through.

### Rollback

```bash
./deploy.sh pst-server-rollback <release-name>
```

Atomically re-points the same symlink at an existing release under
`/var/www/pst_releases/` — including `000-original-live`, the exact
pre-migration state. No rebuild, no retransfer, one `sudo` prompt (same
`ssh -t` mechanism as above). List available releases with:

```bash
ssh pst-server "ls /var/www/pst_releases"
```

### Backups

Two independent copies of the exact pre-migration state exist, neither
of which `deploy.sh` ever modifies or deletes:

- `/var/www/pst_releases/000-original-live/` — the original directory
  itself, moved (not copied) into the release scheme, so it also works
  as an instant rollback target via the command above.
- `/var/backups/pst-pre-symlink-<timestamp>.tar.gz` — a plain tarball,
  completely independent of the release scheme, for the case where you
  want to abandon this whole approach (see below). Both were verified
  byte-for-byte identical to the live site (via `diff -rq` and served
  content hashes, not just response headers) before and after the
  one-time migration and the first test deploy/rollback — both passed.

To fully abandon this scheme later and restore the original plain
directory at `/var/www/html/pst` (not just roll back which release is
live):

```bash
sudo rm /var/www/html/pst
sudo mv /var/www/pst_releases/000-original-live /var/www/html/pst
```

or, if that directory is ever gone, restore from the tarball instead:

```bash
sudo rm -rf /var/www/html/pst
sudo tar xzf /var/backups/pst-pre-symlink-<timestamp>.tar.gz -C /var/www/html
```

### GitHub history mirror

[`project-scoping-tool/pst-server`](https://github.com/project-scoping-tool/pst-server)
is a plain history mirror, checked out locally at
`deploy/pst-server-site/` (auto-cloned the first time you run
`./deploy.sh pst-server`, the same way `auto-test`'s empty repo is —
nothing to lose). **It is not a deployment target**: GitHub Pages is
never enabled for it, there's no `CNAME`, and nothing is ever served from
it — the live site is served entirely from
`/var/www/pst_releases`/`/var/www/html/pst` on the server, as described
above. All it gives you is what `auto-test`/`manual-test` already get for
free from being GitHub Pages repos: a browsable commit per deploy, with
real diffs, on github.com, using the same message you pass to
`./deploy.sh pst-server "..."`. `pst-server-rollback` does not commit
here — it only flips the live symlink, so the history mirror reflects
what was *deployed*, not every rollback.

### Deploy log

Two independent logs exist for this target, for two different purposes:

- `/var/www/pst_releases/deploy.log` (on the server) — one line per
  promote **and** rollback, used by `promote.sh`/`rollback.sh` themselves
  as the on-server audit trail.
- The GitHub history mirror above — one **commit** per promote (not
  rollback), for browsing/diffing the actual deployed content over time.
