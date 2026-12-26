# Reusable release workflows

[gha-aur](https://github.com/jmylchreest/gha-aur) prepares Arch packages in a
keyless job. Download the resulting artifact to review PKGBUILD and .SRCINFO.
For a dry run use the proposed recipe checkout and an existing stable tag.

```yaml
jobs:
  preview:
    uses: jmylchreest/gha/.github/workflows/aur.yml@main
    with:
      packages: example example-bin example-git
      tag: v1.2.3
```

Pin the workflow SHA in production. For stable publication, run after release
success, supply only stable package names, set publish to true and use the
published tag. For Git publication run from the default branch on packaging
changes, supply only -git package names and omit tag. A manual stable rerun
from the default branch reads recipes at the specified release tag.

Pass aur_key and optional author and email as named secrets. A protected
environment can instead provide AUR_SSH_KEY, AUR_USERNAME and AUR_EMAIL.
The publisher downloads the prepared artifact without checking out the
project. Never pass secrets to previews or untrusted callers.

When repository policy limits AUR secrets to release tags, a stable release
job may also include Git recipes. The publisher ignores changes confined
to the seed pkgver and the metadata derived from it. Recipe changes then
reach AUR on the next stable release.

## Git version helper

Use Git with full history and tags, plus Bash. Download git-version.sh at a
reviewed commit, verify the SHA256 and keep it in your checkout or cache.
The script runs locally without calling GitHub. The default is SemVer.
An exact v1.2.3 yields 1.2.3. One commit later, the tag format is v1.2.4-dev.1
and the Arch format is 1.2.4dev1. Use --ref to select an explicit tagged
build at HEAD, including a prerelease. Otherwise only stable ancestors count.

```sh
bash git-version.sh --format arch ./checkout
bash git-version.sh --prefix release/ --format tag
bash git-version.sh --help
```

With a verified copy at tools/git-version.sh, a Justfile can use the same
implementation without installing an action.

```just
version format="semver":
    @bash tools/git-version.sh --format "{{format}}"
```

In a PKGBUILD, add the raw file URL with a full commit SHA to source and
include its independent SHA256 in sha256sums. Version the local filename
to avoid reusing a cached copy after a pin update.

```bash
_helper=FULL_COMMIT_SHA
source=("project::git+https://github.com/owner/project.git"
        "git-version-$_helper.sh::https://raw.githubusercontent.com/jmylchreest/gha/$_helper/git-version.sh")
sha256sums=('SKIP' 'VERIFIED_SHA256')

pkgver() {
    source "$srcdir/git-version-$_helper.sh" || return 1
    arch_pkgver "$srcdir/project"
}
```

The helper is optional. Custom functions can use any makepkg-compatible
version scheme. Run bash test-helper.sh to exercise the CLI and sourced API.

## VCS validation

Git recipes are passed through unchanged. By default the workflow runs
makepkg on a disposable copy after verifying and extracting sources, with
prepare() skipped. Set check-pkgver to `prepare` for functions that need
the preparation step, or `off` for a metadata-only check. The standalone
gha-aur action defaults to `off`. No Git version helper is required.

## Generated recipes and GitHub release files

Pass inline YAML through config to generate binary and Cargo Git packages alongside custom recipes.
The [generator reference](https://github.com/jmylchreest/gha-aur#generate-binary-packages)
covers recipe, config, config-file, description and license. Keep packages
explicit in workflow calls. Only that list is published to AUR.

Stable publication attaches each prepared PKGBUILD to the GitHub release by
default. Give the calling job `permissions: {contents: write}` or disable
this with `attach-pkgbuilds: false` for immutable releases or existing upload
steps. Previews and Git-only pushes never upload release files. Use extra-recipes
to include additional packages in the release without pushing them to AUR.
The upload job runs separately from preparation and AUR publication. It
skips identical assets and refuses to overwrite a different file. For packages
with local sources or install hooks extract the .aur.tar.xz bundle and run
makepkg in the resulting directory. Otherwise rename the downloaded
package.PKGBUILD to PKGBUILD.
