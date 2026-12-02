#!/usr/bin/env bash
#
# Publish the GitHub Actions workflows.
#
# GitHub refuses to accept a workflow file pushed by a PAT that lacks the
# 'workflow' scope, and it enforces the same rule through the API:
#
#   refusing to allow a Personal Access Token to create or update workflow
#   `.github/workflows/build.yml` without `workflow` scope
#
# The workflows are therefore kept in .github/workflows-pending-scope/ and
# moved into place by this script, once the token has that scope.
#
# To grant it:
#   https://github.com/settings/personal-access-tokens
#   -> your token -> Edit -> Repository permissions -> Workflows: Read and write
#
# The token value does not change when you edit a token's permissions.
#
#   ./publish_workflows.sh
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$HERE"

PENDING=".github/workflows-pending-scope"
TARGET=".github/workflows"

if [ -z "${GITHUB_TOKEN:-}" ] && [ -f "$HOME/.github_token" ]; then
  GITHUB_TOKEN="$(cat "$HOME/.github_token")"
fi
if [ -z "${GITHUB_TOKEN:-}" ]; then
  echo "error: no token found. Set GITHUB_TOKEN or write ~/.github_token."
  exit 1
fi

if [ ! -d "$PENDING" ]; then
  echo "nothing to do: $PENDING does not exist"
  exit 0
fi

# ---- check the scope before touching the tree ----
echo "==> Checking whether the token may push workflows"
PROBE=$(mktemp -d)
mkdir -p "$PROBE/.github/workflows"
cp "$PENDING"/*.yml "$PROBE/.github/workflows/" 2>/dev/null || true
if [ -z "$(ls -A "$PROBE/.github/workflows" 2>/dev/null)" ]; then
  echo "error: no workflow files in $PENDING"
  exit 1
fi

# The remote URL has to carry the GitHub USERNAME, not the git author name.
GITHUB_USER="${GITHUB_USER:-$(git -C "$HERE" remote get-url origin | sed -E 's|.*github\.com[:/]+([^/]+)/.*|\1|')}"
if [ -z "$GITHUB_USER" ]; then
  echo "error: cannot determine the GitHub username from the remote."
  echo "       set GITHUB_USER and run this again."
  exit 1
fi
echo "    repository owner: $GITHUB_USER"

# A unique branch name per run: a leftover branch makes the next probe
# fail with "fetch first", which masks the real answer.
PROBE_BRANCH="wf-scope-probe-$(date +%s)-$$"
PROBE_URL="https://$GITHUB_USER:$GITHUB_TOKEN@github.com/$GITHUB_USER/android-rat-no-port-forwarding.git"

cd "$PROBE"
git init -q .
git add -A
git -c user.email=probe@local -c user.name=probe commit -qm "probe"
if GIT_TERMINAL_PROMPT=0 git push "$PROBE_URL" \
     "HEAD:refs/heads/$PROBE_BRANCH" > /tmp/wf_probe.log 2>&1; then
  echo "    the token CAN push workflows"
  git push "$PROBE_URL" --delete "$PROBE_BRANCH" > /dev/null 2>&1 || true
  cd "$HERE"
  rm -rf "$PROBE"
else
  echo "    the token CANNOT push workflows:"
  grep -iE "refusing|error" /tmp/wf_probe.log | head -2 | sed 's/^/      /'
  git push "$PROBE_URL" --delete "$PROBE_BRANCH" > /dev/null 2>&1 || true
  cd "$HERE"
  rm -rf "$PROBE"
  echo
  echo "Grant the scope and run this again:"
  echo "  https://github.com/settings/personal-access-tokens"
  echo "  -> your token -> Edit -> Repository permissions -> Workflows: Read and write"
  exit 1
fi

# ---- move them into place and push ----
# The pending files are gitignored, so they were never tracked and `git mv`
# would fail. Move them with the filesystem and stage them fresh.
echo "==> Moving the workflows into place"
mkdir -p "$TARGET"
for f in "$PENDING"/*.yml; do
  [ -e "$f" ] || continue
  mv -f "$f" "$TARGET/$(basename "$f")"
  echo "    $TARGET/$(basename "$f")"
done
rmdir "$PENDING" 2>/dev/null || true

echo "==> Pushing"
git add -A
git commit -q -m "Add the GitHub Actions build and release workflows

The workflows were held back until the token had the 'workflow' scope,
which GitHub requires before it will accept a workflow file."
git push origin main

echo
echo "Done. The workflows are live:"
git ls-files "$TARGET"
echo
echo "Check them at:"
echo "  https://github.com/dolcevivaco/android-rat-no-port-forwarding/actions"