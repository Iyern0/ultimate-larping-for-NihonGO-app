# Releasing Koe

Every shipped build gets its own version, its own tag and its own GitHub
release. Never replace an existing release's asset — an old APK on a phone and a
new one at the same version number are indistinguishable, and Android will
refuse to install "the same version" as an update.

## 1. Bump the version

`pubspec.yaml`, one line, semver plus the Android version code:

```yaml
version: 0.6.0+6   # name 0.6.0, code 6 — the code must increase every release
```

Add a section to `CHANGELOG.md` that matches this version. If the release notes
and the changelog disagree, the release is wrong.

## 2. Prove it before shipping

```bash
C:/src/flutter/bin/flutter.bat analyze      # must print "No issues found!"
C:/src/flutter/bin/flutter.bat test         # must be all green
C:/src/flutter/bin/flutter.bat build apk --release
```

## 3. Name and hash the artifact

```bash
cp build/app/outputs/flutter-apk/app-release.apk koe-0.6.0.apk
sha256sum koe-0.6.0.apk
```

Do not commit the `.apk`; `/build/` is ignored and release assets live on GitHub.

## 4. Tag and publish

```bash
git add -A && git commit -m "Release 0.6.0"
git tag -a v0.6.0 -m "Koe 0.6.0"
git push origin master --tags
gh release create v0.6.0 koe-0.6.0.apk \
  --title "Koe v0.6.0" \
  --notes-file <(sed -n '/^## 0.6.0/,/^## 0.5.0/p' CHANGELOG.md | head -n -1)
```

## 5. Verify the published asset, not the build

```bash
gh release view v0.6.0
gh api repos/Iyern0/ultimate-larping-for-NihonGO-app/releases/latest \
  --jq '.tag_name, (.assets[] | "\(.name) \(.size) \(.state)")'
```

`"uploaded"` is the only acceptable asset state. A green local build is not a
release; the releases page is the release.

## 6. Log it

Append to `WORKLOG.md`: version, version code, APK size, sha256, commit, and
what was verified versus what still needs a phone.
