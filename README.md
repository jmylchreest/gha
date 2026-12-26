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
