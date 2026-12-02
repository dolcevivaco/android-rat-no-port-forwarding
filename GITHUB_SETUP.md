# Publishing this repository to GitHub

The repo is a git repository already, with three commits on `main`. It needs
a remote and a push.

## 1. Create a token

Open this URL while signed in to your GitHub account:

    https://github.com/settings/personal-access-tokens/new

Fill it in as follows:

| Field | Value |
|---|---|
| Token name | `rat-project` |
| Expiration | 30 days |
| Description | `Push access for the internship project repository` |
| Repository access | **Only select repositories** -> select your new repo |
| Permissions -> Repository permissions -> **Contents** | **Read and write** |

Nothing else is needed. Leave every other permission at "No access".

Click **Generate token** and copy the token. GitHub shows it once only.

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
   GitHub API,
2. adds it as the `origin` remote,
3. stores the credential in `~/.git-credentials` (mode 600) so later pushes
   work without re-entering it,
4. pushes `main` and tags `v1.0.0`.

## 4. Check it

```bash
git -C /mnt/d/rat-project log --oneline
git -C /mnt/d/rat-project remote -v
curl -s https://api.github.com/repos/<your-github-username>/android-rat-no-port-forwarding \
  | python3 -m json.tool | head -20
```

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

## If the repository already exists

The API returns HTTP 422 for a duplicate name. The script prints the error
body and continues to the push, which is what you want - the push then lands
in the existing repository.
