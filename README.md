# Reusable release workflows

Use `@v1` to follow compatible updates or `@v1.0.0` for the first release. For reproducible publishing, pin the reviewed commit SHA.

[gha-aur](https://github.com/jmylchreest/gha-aur) prepares Arch packages in a
keyless job. Download the resulting artifact to review PKGBUILD and .SRCINFO.
A preview uses the proposed checkout. Omit `tag` to test release packages
against GitHub's latest stable release. Pass a published `vX.Y.Z` tag to
replay a specific release. A Git-only preview needs no release.

## Testing a package without a release

For a manual preview, pass the tag of an existing stable release and leave
`publish` false. The workflow tests the caller's current recipes against those
assets. Moving Git sources still use the ref declared in their PKGBUILD.

| `validate` | Checks |
|---|---|
| `metadata` | Default. Prepare recipes and verify release assets. |
| `build` | Also build each applicable package with its declared dependencies, run check() and report namcap diagnostics. |
| `full` | Also install in a separate runtime root, check ELF architecture and linked libraries, run configured smoke tests, switch sibling variants and remove packages. |

Validation requires a workflow revision with these inputs. The original v1.0.0
release predates them. Pin the reviewed revision when adding a caller.
For a manual dropdown add this under `on.workflow_dispatch.inputs`.

```yaml
validate:
  description: Validation depth for non-publishing previews
  type: choice
  options: [metadata, build, full]
  default: metadata
```

Add these inputs to `jobs.preview.with` in the example below.

```yaml
validate: ${{ inputs.validate || 'metadata' }}
architectures: auto
```

Automatic selection reads .SRCINFO and includes native x86_64 and aarch64
runners as needed. A space-separated subset limits the run. The runners use
separate disposable Arch Linux and Arch Linux ARM Docker roots. Plan extra
time for source builds. The validation job has no repository permissions,
publishing credentials or checkout. Only the prepared recipes move between
jobs. If you also request validation in a publishing job, validation must pass
before either AUR publication or release attachments can start.

To test an upgrade, pass `upgrade-from` as a JSON object mapping package names
to reviewed AUR commit SHAs. A baseline is optional and must refer to the same
package. Without one, full validation tests fresh installation and applicable
variant switches only. See the [action documentation](https://github.com/jmylchreest/gha-aur#native-package-validation)
for the smoke-test mapping, upgrade example, trust model and limitations.

## One configuration for publishing and preview

This example belongs in the project's .github/workflows/aur.yml. Call it
from the release workflow after the assets have been uploaded, passing
`release-tag` and granting contents write permission. The example uses a
protected `aur` environment for the publishing key. Forward the same
secret names at each workflow call, including the call from your
release job. Pin both uses to the same reviewed commit in production.

```yaml
name: Arch packages
on:
  workflow_call:
    inputs:
      release-tag:
        type: string
        required: true
    secrets:
      AUR_SSH_KEY:
        required: true
      AUR_USERNAME:
        required: false
      AUR_EMAIL:
        required: false
  pull_request:
  workflow_dispatch:
    inputs:
      tag:
        description: Optional stable release to preview
        type: string
permissions:
  contents: read
jobs:
  stable:
    if: inputs.release-tag != ''
    permissions:
      contents: write
    uses: jmylchreest/gha/.github/workflows/aur.yml@v1
    with:
      packages: &packages example-bin example-git
      config: &recipes |
        defaults:
          description: Command line client for Example
          license: MIT
        packages:
          example-bin: {}
          example-git:
            build-system: cargo
            seed: "1.2.3"
      tag: ${{ inputs.release-tag }}
      publish: true
      environment: aur
    secrets:
      AUR_SSH_KEY: ${{ secrets.AUR_SSH_KEY }}
      AUR_USERNAME: ${{ secrets.AUR_USERNAME }}
      AUR_EMAIL: ${{ secrets.AUR_EMAIL }}
  preview:
    if: ${{ !inputs.release-tag }}
    uses: jmylchreest/gha/.github/workflows/aur.yml@v1
    with:
      packages: *packages
      config: *recipes
      tag: ${{ inputs.tag }}
```

The YAML anchors share the package list and inline configuration within
one workflow. The preview keeps read-only permissions, verifies release
digests and uploads `aur-ready-<tag>` for inspection. Automatic selection
applies only to previews. The latest release must have a supported tag
and the expected assets. If it does not, choose a compatible tag manually.

Pin the workflow SHA in production. For stable publication, run after release
success, supply only stable package names, set publish to true and use the
published tag. For Git publication run from the default branch on packaging
changes, supply only -git package names and omit tag. A manual stable rerun
from the default branch reads recipes at the specified release tag.

For repository secrets, pass `aur_key` and optionally `author` and `email`.
For environment secrets, use the exact names above. [GitHub requires the
caller to forward each name](https://docs.github.com/en/actions/how-tos/reuse-automations/reuse-workflows#using-inputs-and-secrets-in-a-reusable-workflow)
even if the value exists only in the publishing environment. An omitted
name resolves to an empty string. The environment must allow the tag or
branch that starts the deployment.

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

Handwritten Git recipes are passed through unchanged. By default the workflow runs
makepkg on a disposable copy after verifying and extracting sources, with
prepare() skipped. Set check-pkgver to `prepare` for functions that need
the preparation step, or `off` for a metadata-only check. The standalone
gha-aur action defaults to `off`. No Git version helper is required.

## Generated recipes and GitHub release files

Pass inline YAML through config to generate binary and Cargo Git packages alongside custom recipes.
The [generator reference](https://github.com/jmylchreest/gha-aur#generate-binary-packages)
covers recipe, config, config-file, description and license. Keep packages
explicit in workflow calls. Only that list is published to AUR.

Generated variants provide the versioned base package and conflict with it.
A configured -bin and -git pair also conflict with each other. See the
[defaults and overrides](https://github.com/jmylchreest/gha-aur#package-relationships)
before upgrading. The generator detects flat and archive-named directories
from their contents. Set root explicitly to resolve ambiguous layouts.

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
