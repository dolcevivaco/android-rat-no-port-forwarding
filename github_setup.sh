#!/usr/bin/env bash
#
# One-time GitHub setup for this repo.
#
# Creates the remote, pushes, and sets up the credential helper so later
# pushes work without re-entering the token.
#
#   ./github_setup.sh <github-username> [repo-name]
#
# The token is read from GITHUB_TOKEN in the environment, or from
# ~/.github_token (mode 600). It is never written into the repository.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$HERE"

USER="${1:-}"
REPO="${2:-android-rat-no-port-forwarding}"

if [ -z "$USER" ]; then
  echo "usage: $0 <github-username> [repo-name]"
  exit 2
fi

# ---- locate a token ----
if [ -z "${GITHUB_TOKEN:-}" ] && [ -f "$HOME/.github_token" ]; then
  GITHUB_TOKEN="$(cat "$HOME/.github_token")"
fi

if [ -z "${GITHUB_TOKEN:-}" ]; then
  cat <<'EOF'
error: no GitHub token found.

Create one at:
  https://github.com/settings/personal-access-tokens/new

  Token name:   rat-project
  Expiration:   30 days
  Repository access:  All repositories
  Repository permissions -> Contents: Read and write

Then either:
  export GITHUB_TOKEN=github_pat_...          (this shell only)
or:
  echo 'github_pat_...' > ~/.github_token && chmod 600 ~/.github_token
EOF
  exit 1
fi

api() {
  curl -s -H "Authorization: Bearer $GITHUB_TOKEN" \
       -H "Accept: application/vnd.github+json" \
       -H "X-GitHub-Api-Version: 2022-11-28" "$@"
}

# ---- ensure the repository exists ----
EXISTING=$(api "https://api.github.com/repos/$USER/$REPO" \
  | python3 -c "import sys,json;d=json.load(sys.stdin);print(d.get('full_name',''))" 2>/dev/null || true)

if [ -n "$EXISTING" ]; then
  echo "==> Repository $EXISTING already exists"
else
  echo "==> Creating the repository $USER/$REPO via the GitHub API"
  STATUS=$(api -o /tmp/gh_create.json -w "%{http_code}" \
    -X POST https://api.github.com/user/repos \
    -d "{\"name\":\"$REPO\",\"description\":\"Academic study of a NAT-independent Android RAT channel using a cloud relay instead of port forwarding\",\"private\":false,\"auto_init\":false,\"license_template\":\"mit\"}")

  if [ "$STATUS" != "201" ]; then
    echo "    could not create (HTTP $STATUS):"
    python3 -c "import json;d=json.load(open('/tmp/gh_create.json'));print('   ',d.get('message'))" 2>/dev/null || true
    echo
    echo "    A fine-grained token needs the 'Repository creation: write' permission"
    echo "    under ACCOUNT permissions to create a repo through the API. If that is"
    echo "    not granted, create an empty public repo named '$REPO' at"
    echo "    https://github.com/new (no README, no .gitignore, no licence) and"
    echo "    run this script again."
    exit 1
  fi
  echo "    created"
fi

echo "==> Configuring the remote"
git remote remove origin 2>/dev/null || true
git remote add origin "https://github.com/$USER/$REPO.git"

echo "==> Configuring the credential helper (token stays out of the repo)"
git config credential.helper store
printf 'https://%s:%s@github.com\n' "$USER" "$GITHUB_TOKEN" > "$HOME/.git-credentials"
chmod 600 "$HOME/.git-credentials"

echo "==> Pushing"
git push -u origin main

echo
echo "==> Adding a release tag"
git tag -a v1.0.0 -m "First working release: relay, console and Android payload" 2>/dev/null || true
git push origin v1.0.0 2>/dev/null || true

echo
echo "Done. Repository: https://github.com/$USER/$REPO"
echo
echo "To clone on another machine:"
echo "  git clone https://github.com/$USER/$REPO.git"
echo "  cd $REPO/android && ./setup_and_build.sh"
