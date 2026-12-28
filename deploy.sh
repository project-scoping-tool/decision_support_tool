#!/usr/bin/env bash
# deploy.sh — builds, validates, and deploys Flutter web builds for the
# PST project's test deployments.
#
#   ./deploy.sh auto-test "Commit message"
#   ./deploy.sh manual-test "Commit message"
#   ./deploy.sh pst-server "Deploy message"
#   ./deploy.sh pst-server-rollback <release-name>
#
# auto-test and manual-test: each run builds the current Flutter source
# (no branch switching), validates the output, syncs it into the target
# deployment checkout, and then automatically runs `git add -A` / `git
# commit` / `git push origin main` in that checkout — but only after
# verifying the checkout's remote and current branch match exactly what's
# expected. If verification fails, or the build/validation fails, the
# script stops immediately before making any git change. If nothing
# changed, commit and push are skipped.
#
# A commit message is required for both commands; there is no default.
# The "production" branch (and anything that isn't "main") is never
# touched by this script, in either deployment checkout.
#
# pst-server: a real Apache box, not GitHub Pages — the live site is never
# served from git, it's served from the release directories/symlink on the
# server itself (see deploy/README.md and deploy/pst-server-scripts/ for
# that: atomic symlink promote/rollback via `sudo` over `ssh -t`, which
# will prompt for your sudo password interactively). A git commit/push to
# project-scoping-tool/pst-server.git happens too, but only as a
# browsable history mirror of what was deployed — it is never the
# deployment mechanism itself, and a failure pushing it never undoes an
# already-successful live promote.
#
# deploy/manual-test-site is the one and only local git checkout this
# script uses for project-scoping-tool/pst-test-site. It must already
# exist (clone it yourself first — see the error message if it's
# missing); this script never clones it automatically, since, unlike
# pst-auto-test-site, it already carries real deployment history.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$SCRIPT_DIR"
FLUTTER_DIR="$REPO_ROOT/flutter/decision_support_tool"
DEPLOY_ROOT="$REPO_ROOT/deploy"

DEPLOY_BRANCH="main"

AUTO_TEST_REPO_URL="https://github.com/project-scoping-tool/pst-auto-test-site.git"
AUTO_TEST_DIR="$DEPLOY_ROOT/auto-test-site"
# pst-auto-test-site now has a custom domain (pst-auto-test.edum8.us) at
# the repo root — confirmed via `gh api repos/project-scoping-tool/
# pst-auto-test-site/pages`. Base href must be "/", matching the domain
# root, not "/pst-auto-test-site/" (that only applied to the old default
# GitHub *project page* URL, before the custom domain was set up — serving
# "/" under that base href is exactly what produced the blank-white-screen
# bug: every asset request 404'd against the custom domain's root).
AUTO_TEST_BASE_HREF="/"
# Written into AUTO_TEST_DIR after every sync (see cmd_auto_test) so the
# custom domain survives even though `flutter build web` knows nothing
# about it and rsync --delete would otherwise remove it, since it isn't
# part of the Flutter build output.
AUTO_TEST_CNAME="pst-auto-test.edum8.us"

MANUAL_TEST_REPO_URL="https://github.com/project-scoping-tool/pst-test-site.git"
MANUAL_TEST_DIR="$DEPLOY_ROOT/manual-test-site"
# Matches pst-test-site's actual existing config: a custom domain
# (pst-test.edum8.us) at the repo root, confirmed via
# `gh api repos/project-scoping-tool/pst-test-site/pages`.
MANUAL_TEST_BASE_HREF="/"
# Written into MANUAL_TEST_DIR after every sync (see cmd_manual_test), for
# the same reason as AUTO_TEST_CNAME above: `flutter build web` doesn't
# produce this file, so rsync --delete would otherwise remove it.
MANUAL_TEST_CNAME="pst-test.edum8.us"

# pst-server is a real Apache box (transit.ce.unlv.edu, aliased in
# ~/.ssh/config as "pst-server"), not GitHub Pages, so there is no
# git checkout here — deploy.sh builds locally, rsyncs the build to a
# staging dir the deploying user already owns (no sudo needed for that
# part), then runs the small promote.sh script on the server via
# `ssh -t ... sudo ...` so sudo can prompt for a password interactively.
# See deploy/pst-server-scripts/ and deploy/README.md for the full design.
#
# https://www.trc.unlv.edu/pst/ is served from DocumentRoot /var/www/html,
# as a subdirectory alongside the unrelated TRC homepage and the OTS
# project — so, unlike auto-test/manual-test, the base href must be the
# subdirectory path, not "/".
PST_SERVER_HOST="pst-server"
PST_SERVER_BASE_HREF="/pst/"
# Owned by the deploying user (no sudo needed to write here).
PST_SERVER_STAGING_BASE="/home/metehan/pst-deploy-staging"
# Deliberately OUTSIDE Apache's DocumentRoot (/var/www/html) so release
# history and the deploy log are never web-accessible.
PST_SERVER_RELEASES_DIR="/var/www/pst_releases"
PST_SERVER_LIVE_LINK="/var/www/html/pst"
PST_SERVER_SCRIPTS_DIR="$REPO_ROOT/deploy/pst-server-scripts"
# History-mirror-only: a GitHub repo that records every pst-server deploy
# as a commit, for visibility/diffing in a browser. Never used to serve
# anything (no GitHub Pages, no CNAME) -- the live site is served from
# PST_SERVER_RELEASES_DIR/PST_SERVER_LIVE_LINK on the server, above.
PST_SERVER_REPO_URL="https://github.com/project-scoping-tool/pst-server.git"
PST_SERVER_LOCAL_DIR="$DEPLOY_ROOT/pst-server-site"

# Paths this script will never build into directly (build output always
# goes to a throwaway raw-build dir first; it's rsynced into a deployment
# checkout only after that checkout's remote/branch have been verified).
# flutter/decision_support_tool/build/ in particular is plain Flutter
# build output with no git checkout of its own — deploy.sh has no
# deployment target there at all.
PROTECTED_BUILD_PATHS=(
  "$FLUTTER_DIR/build"
  "$REPO_ROOT/landing_page_design"
)

guard_build_path() {
  local target="$1"
  for forbidden in "${PROTECTED_BUILD_PATHS[@]}"; do
    case "$target" in
      "$forbidden"*)
        echo "ERROR: refusing to build into '$target' — inside protected path '$forbidden'." >&2
        exit 1
        ;;
    esac
  done
}

build_flutter() {
  local base_href="$1" out_dir="$2"
  guard_build_path "$out_dir"
  echo "==> Building Flutter web (base-href=$base_href) into $out_dir"
  rm -rf "$out_dir"
  mkdir -p "$out_dir"
  (cd "$FLUTTER_DIR" && flutter build web --release --base-href "$base_href" --output "$out_dir")
  cp "$out_dir/index.html" "$out_dir/404.html"
  touch "$out_dir/.nojekyll"
}

validate_build() {
  local dir="$1" expected_href="$2"
  echo "==> Validating build at $dir"
  local required=(index.html 404.html main.dart.js flutter_bootstrap.js flutter_service_worker.js manifest.json canvaskit assets)
  for f in "${required[@]}"; do
    if [[ ! -e "$dir/$f" ]]; then
      echo "ERROR: expected build output '$f' missing from $dir" >&2
      exit 1
    fi
  done
  if grep -q '\$FLUTTER_BASE_HREF' "$dir/index.html"; then
    echo "ERROR: base href placeholder was not substituted in $dir/index.html" >&2
    exit 1
  fi
  if ! grep -q "base href=\"$expected_href\"" "$dir/index.html"; then
    echo "ERROR: $dir/index.html base href does not match expected '$expected_href'" >&2
    exit 1
  fi
  echo "    OK: required files present, base href is '$expected_href'."
}

# Verifies a deployment checkout's remote and current branch before any
# git-mutating command is allowed to run against it. Exits non-zero (via
# `set -e`, since this runs in the main shell) on any mismatch.
verify_checkout() {
  local dir="$1" expected_remote="$2" expected_branch="$3"

  if [[ ! -d "$dir/.git" ]]; then
    echo "ERROR: '$dir' is not a git checkout (.git missing). Refusing to continue." >&2
    exit 1
  fi

  local remote_url
  remote_url="$(git -C "$dir" remote get-url origin)"
  if [[ "$remote_url" != "$expected_remote" ]]; then
    echo "ERROR: '$dir' origin ('$remote_url') does not match expected '$expected_remote'. Refusing to continue." >&2
    exit 1
  fi

  local current_branch
  current_branch="$(git -C "$dir" rev-parse --abbrev-ref HEAD)"
  if [[ "$current_branch" != "$expected_branch" ]]; then
    echo "ERROR: '$dir' is on branch '$current_branch', expected '$expected_branch'." >&2
    echo "       This script never switches branches or touches any branch other than" >&2
    echo "       '$expected_branch' (in particular, it will not touch 'production')." >&2
    exit 1
  fi

  # Fetch (read-only -- only updates the origin/* remote-tracking ref,
  # never the local branch or working tree) and refuse to build on top of
  # a checkout that's behind its remote. Without this, a build+commit
  # would still happen before the eventual `git push` is rejected
  # (non-fast-forward), wasting a full build cycle and leaving a stray
  # local commit that needs manual untangling.
  git -C "$dir" fetch origin "$expected_branch" --quiet
  local local_rev remote_rev
  local_rev="$(git -C "$dir" rev-parse "$expected_branch")"
  remote_rev="$(git -C "$dir" rev-parse "origin/$expected_branch")"
  if [[ "$local_rev" != "$remote_rev" ]]; then
    echo "ERROR: '$dir' ($expected_branch) is out of sync with origin/$expected_branch." >&2
    echo "       local:  $local_rev" >&2
    echo "       origin: $remote_rev" >&2
    echo "       Sync this checkout yourself first (e.g. 'git pull --ff-only') --" >&2
    echo "       this script never pulls, merges, or rebases automatically." >&2
    exit 1
  fi

  local dirty_before
  dirty_before="$(git -C "$dir" status --porcelain)"
  if [[ -n "$dirty_before" ]]; then
    echo "ERROR: '$dir' already has uncommitted changes before this run:" >&2
    echo "$dirty_before" | sed 's/^/    /' >&2
    echo "       Refusing to build on top of a dirty checkout — resolve this yourself first." >&2
    exit 1
  fi

  echo "    OK: '$dir' -> origin '$remote_url', branch '$current_branch', clean, in sync with origin."
}

# Stages, commits, and pushes a deployment checkout, but only after
# verify_checkout has already confirmed its remote/branch. Skips commit
# and push (not an error) if there is nothing to commit.
commit_and_push() {
  local dir="$1" branch="$2" message="$3"

  echo "==> Staging changes in $dir"
  git -C "$dir" add -A

  if git -C "$dir" diff --cached --quiet; then
    echo "No changes to commit in $dir - skipping commit and push."
    return 0
  fi

  echo "==> Committing in $dir"
  git -C "$dir" commit -m "$message"

  echo "==> Pushing $branch to origin"
  git -C "$dir" push origin "$branch"

  echo "    Pushed $(git -C "$dir" rev-parse --short HEAD) to $branch."
}

cmd_auto_test() {
  local message="$1"
  mkdir -p "$DEPLOY_ROOT"

  if [[ ! -d "$AUTO_TEST_DIR" ]]; then
    echo "==> Cloning $AUTO_TEST_REPO_URL into $AUTO_TEST_DIR"
    echo "    (this repo is new/empty on GitHub - zero commits, nothing to lose)"
    git clone "$AUTO_TEST_REPO_URL" "$AUTO_TEST_DIR"
    git -C "$AUTO_TEST_DIR" checkout -B "$DEPLOY_BRANCH" 2>/dev/null || true
  fi

  verify_checkout "$AUTO_TEST_DIR" "$AUTO_TEST_REPO_URL" "$DEPLOY_BRANCH"

  local raw_dir="$DEPLOY_ROOT/.auto-test-raw-build"
  build_flutter "$AUTO_TEST_BASE_HREF" "$raw_dir"
  validate_build "$raw_dir" "$AUTO_TEST_BASE_HREF"

  echo "==> Syncing build output into $AUTO_TEST_DIR (working tree only, .git untouched)"
  rsync -a --delete --exclude='.git' "$raw_dir"/ "$AUTO_TEST_DIR"/
  rm -rf "$raw_dir"

  # Re-asserted after every sync (not just created once) so a custom-domain
  # deploy is self-healing: this survives even if it was ever previously
  # deleted by rsync --delete, since it's never part of the Flutter build
  # output rsync just replaced.
  echo "==> Writing CNAME ($AUTO_TEST_CNAME)"
  echo "$AUTO_TEST_CNAME" > "$AUTO_TEST_DIR/CNAME"

  commit_and_push "$AUTO_TEST_DIR" "$DEPLOY_BRANCH" "$message"
}

cmd_manual_test() {
  local message="$1"
  mkdir -p "$DEPLOY_ROOT"

  if [[ ! -d "$MANUAL_TEST_DIR" ]]; then
    cat <<EOF >&2
ERROR: $MANUAL_TEST_DIR does not exist yet.

pst-test-site already carries real deployment history, so this script
will not clone it automatically. Set it up yourself first:

  git clone $MANUAL_TEST_REPO_URL "$MANUAL_TEST_DIR"

Then re-run: $0 manual-test "$message"
EOF
    exit 1
  fi

  # Verified before building anything, so a misconfigured checkout never
  # even costs a build, and a dirty checkout is never built on top of.
  verify_checkout "$MANUAL_TEST_DIR" "$MANUAL_TEST_REPO_URL" "$DEPLOY_BRANCH"

  local raw_dir="$DEPLOY_ROOT/.manual-test-raw-build"
  build_flutter "$MANUAL_TEST_BASE_HREF" "$raw_dir"
  validate_build "$raw_dir" "$MANUAL_TEST_BASE_HREF"

  echo "==> Syncing build output into $MANUAL_TEST_DIR (working tree only, .git untouched)"
  rsync -a --delete --exclude='.git' "$raw_dir"/ "$MANUAL_TEST_DIR"/
  rm -rf "$raw_dir"

  # Re-asserted after every sync, same reasoning as cmd_auto_test: this
  # file is never part of the Flutter build output, so rsync --delete
  # would otherwise remove it on every single deploy.
  echo "==> Writing CNAME ($MANUAL_TEST_CNAME)"
  echo "$MANUAL_TEST_CNAME" > "$MANUAL_TEST_DIR/CNAME"

  commit_and_push "$MANUAL_TEST_DIR" "$DEPLOY_BRANCH" "$message"
}

cmd_pst_server() {
  local message="$1"
  local release_name
  release_name="$(date +%Y%m%d-%H%M%S)"

  mkdir -p "$DEPLOY_ROOT"

  if [[ ! -d "$PST_SERVER_LOCAL_DIR" ]]; then
    echo "==> Cloning $PST_SERVER_REPO_URL into $PST_SERVER_LOCAL_DIR"
    echo "    (this repo is new/empty on GitHub - zero commits, nothing to lose)"
    # A genuinely history-less remote (no commits at all yet, as when
    # this repo was just created) makes `git clone` itself exit non-zero
    # with "ambiguous argument 'HEAD'" even though it still creates a
    # perfectly usable local repo with origin correctly configured --
    # there's just nothing to check out yet. Tolerate that one specific
    # case; if clone didn't even create a .git directory, that's a real
    # failure and must still stop the script.
    git clone "$PST_SERVER_REPO_URL" "$PST_SERVER_LOCAL_DIR" || true
    if [[ ! -d "$PST_SERVER_LOCAL_DIR/.git" ]]; then
      echo "ERROR: failed to clone $PST_SERVER_REPO_URL into $PST_SERVER_LOCAL_DIR." >&2
      exit 1
    fi
    git -C "$PST_SERVER_LOCAL_DIR" checkout -B "$DEPLOY_BRANCH" 2>/dev/null || true
  fi

  if git -C "$PST_SERVER_LOCAL_DIR" rev-parse --verify -q HEAD >/dev/null; then
    # This checkout is only a history mirror (see the PST_SERVER_REPO_URL
    # comment above) but still gets the same safety checks as every other
    # deployment checkout, so a misconfigured remote/branch/dirty tree is
    # caught before a build is wasted on it.
    verify_checkout "$PST_SERVER_LOCAL_DIR" "$PST_SERVER_REPO_URL" "$DEPLOY_BRANCH"
  else
    # Nothing has ever been pushed to this repo yet, so there is no
    # "origin/$DEPLOY_BRANCH" to compare against and no existing commit
    # to be dirty relative to -- verify_checkout's usual in-sync/clean
    # checks all assume at least one commit already exists, so they don't
    # apply on this very first deploy. Just confirm the remote/branch are
    # what's expected; the commit_and_push below establishes real history
    # from here on, and every later deploy goes through the normal
    # verify_checkout path above instead of this one.
    echo "==> $PST_SERVER_LOCAL_DIR has no commits yet (first deploy to this repo) -- skipping the in-sync check"
    local remote_url
    remote_url="$(git -C "$PST_SERVER_LOCAL_DIR" remote get-url origin)"
    if [[ "$remote_url" != "$PST_SERVER_REPO_URL" ]]; then
      echo "ERROR: '$PST_SERVER_LOCAL_DIR' origin ('$remote_url') does not match expected '$PST_SERVER_REPO_URL'." >&2
      exit 1
    fi
    # `rev-parse --abbrev-ref HEAD` (what verify_checkout uses) requires
    # at least one commit to resolve and fails with the same "ambiguous
    # argument 'HEAD'" error on a truly unborn branch; `symbolic-ref`
    # reads the ref itself and works regardless of commit history.
    local current_branch
    current_branch="$(git -C "$PST_SERVER_LOCAL_DIR" symbolic-ref --short HEAD)"
    if [[ "$current_branch" != "$DEPLOY_BRANCH" ]]; then
      echo "ERROR: '$PST_SERVER_LOCAL_DIR' is on branch '$current_branch', expected '$DEPLOY_BRANCH'." >&2
      exit 1
    fi
  fi

  local raw_dir="$DEPLOY_ROOT/.pst-server-raw-build"
  build_flutter "$PST_SERVER_BASE_HREF" "$raw_dir"
  validate_build "$raw_dir" "$PST_SERVER_BASE_HREF"

  local staging_dir="$PST_SERVER_STAGING_BASE/$release_name"
  echo "==> Staging build on $PST_SERVER_HOST:$staging_dir"
  ssh "$PST_SERVER_HOST" "mkdir -p '$PST_SERVER_STAGING_BASE'"
  rsync -az --delete -e ssh "$raw_dir"/ "$PST_SERVER_HOST:$staging_dir/"

  echo "==> Copying promote script to $PST_SERVER_HOST"
  scp "$PST_SERVER_SCRIPTS_DIR/promote.sh" "$PST_SERVER_HOST:/home/metehan/.pst-deploy-promote.sh"

  echo "==> Promoting release '$release_name' on $PST_SERVER_HOST (sudo password required)"
  ssh -t "$PST_SERVER_HOST" "sudo bash /home/metehan/.pst-deploy-promote.sh '$staging_dir' '$release_name' '$message'"

  echo "    Deployed release '$release_name' -> $PST_SERVER_HOST:$PST_SERVER_LIVE_LINK"

  # Recorded only after the live promote above has already succeeded --
  # this is a history mirror, not the deployment itself, so a failure
  # here (e.g. pushing to GitHub) must never read as the deploy failing.
  echo "==> Recording release '$release_name' in $PST_SERVER_REPO_URL"
  rsync -a --delete --exclude='.git' "$raw_dir"/ "$PST_SERVER_LOCAL_DIR"/
  rm -rf "$raw_dir"
  commit_and_push "$PST_SERVER_LOCAL_DIR" "$DEPLOY_BRANCH" "$message"
}

cmd_pst_server_rollback() {
  local release_name="$1"

  echo "==> Copying rollback script to $PST_SERVER_HOST"
  scp "$PST_SERVER_SCRIPTS_DIR/rollback.sh" "$PST_SERVER_HOST:/home/metehan/.pst-deploy-rollback.sh"

  echo "==> Rolling back to release '$release_name' on $PST_SERVER_HOST (sudo password required)"
  ssh -t "$PST_SERVER_HOST" "sudo bash /home/metehan/.pst-deploy-rollback.sh '$release_name'"
}

usage() {
  echo "Usage: $0 {auto-test|manual-test|pst-server} \"Commit message\"" >&2
  echo "       $0 pst-server-rollback <release-name>" >&2
  exit 1
}

TARGET="${1:-}"
MESSAGE="${2:-}"

case "$TARGET" in
  auto-test|manual-test|pst-server|pst-server-rollback) ;;
  *) usage ;;
esac

if [[ "$TARGET" == "pst-server-rollback" ]]; then
  if [[ -z "$MESSAGE" ]]; then
    echo "ERROR: a release name is required: $0 pst-server-rollback <release-name>" >&2
    echo "       List available releases: ssh $PST_SERVER_HOST \"ls $PST_SERVER_RELEASES_DIR\"" >&2
    exit 1
  fi
elif [[ -z "$MESSAGE" ]]; then
  echo "ERROR: a commit message is required: $0 $TARGET \"Commit message\"" >&2
  exit 1
fi

case "$TARGET" in
  auto-test) cmd_auto_test "$MESSAGE" ;;
  manual-test) cmd_manual_test "$MESSAGE" ;;
  pst-server) cmd_pst_server "$MESSAGE" ;;
  pst-server-rollback) cmd_pst_server_rollback "$MESSAGE" ;;
esac
