# Making a release

1. In a pull request, set the version in `pubspec.yaml` with a build number
   higher than the last build's, add it to `CHANGELOG.md`, and write the
   release text in `docs/releases/sync-v<version>.md`.
2. Merge it. **Device builds** then builds the Windows zip and the Android APK.
3. Try that build. It is on the test builds page.
4. Start **Device builds** again on the work branch, with the ID of that run
   (the number in its address) as `release_run`. This builds nothing: it
   publishes the files of that run as release `v<version>`.

Do not push a `v*` tag by hand. It would start upstream's release workflows
for all platforms. The tag made in step 4 does not start any.
