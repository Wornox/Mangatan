# Branches and releases

## Branches

| Branch | What it holds |
| --- | --- |
| `main` | The released, working version. It is the front page, and moves only at a release |
| `claude/wizardly-darwin-faf2xi` | Where new features are tested. Pull requests go into this one, and builds are made from it |
| `Mangatan` | An untouched copy of `main` of [1Selxo/Mangatan](https://github.com/1Selxo/Mangatan). Nothing of this fork goes into it |

Do not press GitHub's **Update branch** (or **Sync fork**) on `main`: it would
mix untested upstream changes into the released version. To take in a newer
Mangatan, update the `Mangatan` branch, then merge it through a pull request
into the testing branch, and raise `upstreamVersion` there.

To update the copy, with read access to upstream only:

```bash
git fetch https://github.com/1Selxo/Mangatan main
git push origin FETCH_HEAD:refs/heads/Mangatan
```

## Version numbers

A release is called `Mangatan Sync 1.0.1 (1.3.6)`: this fork's own version, then
the Mangatan version it is based on. The second comes from `upstreamVersion` and
also shows in **About**. Tags and `pubspec.yaml` hold only the first.

## Making a release

1. In a pull request, set the version in `pubspec.yaml` with a build number
   higher than the last build's, add it to `CHANGELOG.md`, and write the
   release text in `docs/releases/sync-v<version>.md`.
2. Merge it. **Device builds** then builds the Windows zip, the Linux archive
   and the Android APK.
3. Try that build. It is on the test builds page.
4. Start **Device builds** again on the work branch, with the ID of that run
   (the number in its address) as `release_run`. This builds nothing: it
   publishes the files of that run as release `v<version>`.
5. Move `main` up to the released commit. It must be a fast-forward, never a
   forced push:

   ```bash
   git fetch origin tag v<version>
   git push origin v<version>^{commit}:refs/heads/main
   ```

Do not push a `v*` tag by hand. It would start upstream's release workflows
for all platforms. The tag made in step 4 does not start any.
