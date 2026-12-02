# Publishing this repository to GitHub

The repo is a git repository already, with its commits on `main`. It needs a
remote and a push.

## 1. Create a token

Open this URL while signed in to your GitHub account:

    https://github.com/settings/personal-access-tokens/new

Fill it in as follows:

| Field | Value |
|---|---|
| Token name | `rat-project` |
| Resource owner | your account |
| Expiration | 30 days |
| Description | `Push access for the internship project repository` |
| Repository access | **All repositories** |
| Permissions -> Repository permissions -> **Contents** | **Read and write** |

Nothing else is needed. Leave every other permission at "No access".

Click **Generate token** and copy the token. GitHub shows it once only.

### Two permissions that are easy to miss

**"Repository creation" lives under Account permissions, not Repository
permissions.** If the token is scoped to "Only select repositories" and the
repository does not exist yet, there is nothing to select, and the API
refuses to create one:

    403 {"message": "Resource not accessible by personal access token"}

The `POST /user/repos` endpoint accepts either `administration=write` or
`repository_creation=write`. Scroll to the **Account permissions** section at
the bottom of the token-edit page and set **Repository creation** to
**Read and write**. The token string does not change when you edit a token's
permissions.

**Pushing `.github/workflows/` needs the `workflow` scope.** A PAT without it
is refused with:

    refusing to allow a Personal Access Token to create or update workflow

GitHub enforces this through the API as well - `POST /contents/.github/workflows/...`
returns 403 for a token with only `contents=write`, because a workflow file
is treated differently from any other file. There is no way around it with
the same token.

So the workflow files are kept out of the tree until the token has that
scope. Once it does:

```bash
./publish_workflows.sh
```

That checks the scope first, moves the files from
`.github/workflows-pending-scope/` into `.github/workflows/`, and pushes.
Until then they can also be added by hand through the GitHub UI, which
needs no token at all.

## 2. Give the token to the push script

Do not paste the token into the repository or commit it. Either:

```bash
export GITHUB_TOKEN=github_pat_...          # this shell only
```

or:

```bash
echo 'github_pat_...' > ~/.github_token
chmod 600 ~/.github_token
```

## 3. Create and push

```bash
cd /mnt/d/rat-project
./github_setup.sh <your-github-username>
```

The script:

1. creates the public repository `android-rat-no-port-forwarding` through the
   GitHub API, or reuses it if it already exists,
2. adds it as the `origin` remote,
3. stores the credential in `~/.git-credentials` (mode 600) so later pushes
   work without re-entering it,
4. pushes `main` and tags `v1.0.0`.

If you prefer to create the repository by hand, make an **empty** public
repository named `android-rat-no-port-forwarding` at https://github.com/new
- no README, no `.gitignore`, no licence - and the script will use it.

## 4. Check it

```bash
git -C /mnt/d/rat-project log --oneline
git -C /mnt/d/rat-project remote -v
curl -s https://api.github.com/repos/<your-github-username>/android-rat-no-port-forwarding \
  | python3 -m json.tool | head -20
```

The repository description and topics need the `administration=write`
permission to set through the API; without it they stay empty. They are not
required - the README carries the context.

## Cloning on another machine

```bash
git clone https://github.com/<your-github-username>/android-rat-no-port-forwarding.git
cd android-rat-no-port-forwarding/android
./setup_and_build.sh
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

`setup_and_build.sh` installs a local JDK, Gradle and Android SDK under
`./toolchain` (no root needed) and then builds the APK. If Android Studio is
already installed, open the `android/` directory in it instead.

To check the whole thing end to end from a clean copy:

```bash
./verify_clone.sh
```

That clones the published repository into a fresh directory, builds the APK
from the clone, and runs both test suites.

## If the repository already exists

The API returns HTTP 422 for a duplicate name. The script prints the error
body and continues to the push, which is what you want - the push then lands
in the existing repository.