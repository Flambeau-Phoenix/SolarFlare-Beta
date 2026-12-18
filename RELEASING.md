# Releasing SolarFlare

Use one reviewed install tree and one ZIP for GitHub and Nexus. The release
workflow packages prebuilt binaries; it does not fetch private GameLib dependencies
or compile Haxe on GitHub. Pushes and pull requests validate only. Publication is
an explicit **Actions → Validate and publish SolarFlare → Run workflow** action.

## Names and identity

`tools/release-config.json` is the publishing target. Keep the name **SolarFlare**
and Nexus persistent file ID **8309172**. The Farever page number is **12**; it is
not the persistent file ID. Use **Upload new version** on that file for any manual
fallback. Never create another group for an ordinary full-mod update. Optional
helpers and historical PTR variants remain separate.

Use a tag/version such as `v7.6b` and archive name `SolarFlare_v7.6b.zip`.
Versions belong in version fields, tags, changelogs and archive filenames.
The preferred stable Nexus page title is
**Solar Flare - Custom UI - Auras - Action Bars**. Its website title is edited on
Nexus; the current API only supports editing summary and description.

The legacy root `mod.file` is retired. Packaging omits any staged copy and
validation rejects it in the resulting archive. The obsolete learned-cast cache
`hlx/mods/solarflare/assets/cdb/skill-cast-times.json` is also omitted: the release
uses session-only learning and deletes that legacy cache on startup. It must not
be shipped as an asset. Do not add speculative game
compatibility bounds. HLX's missing game-version driver disables compatibility
gating; it does not disable mod loading or prove compatibility.

## Prepare the release

1. Work from the source directory containing `compile.hxml`. Run the focused Haxe
   tests and target check appropriate to the actual changes. Run the release
   architecture verifier, build with `haxe compile.hxml`, and perform the native
   Farever smoke checks. Launch Farever through Steam, not by starting Farever.exe
   directly: a direct launch is not a valid server-connectivity test. Verify both
   F6/cursor/profile behavior and an actual server connection. A packaging pass
   does not establish live compatibility.
2. Copy the reviewed module to both `solarflare.hl` and
   `SolarFlare_Mod_Install/hlx/mods/solarflare/solarflare.hl` in this repository.
   Keep the canonical assets in that install tree current. Keep each native helper
   byte-identical between `SF Helpers - HLX Plugins/` and the install tree. Include
   `sfcanvas`, `sfcursor` and `sfimgui` from the tested set. Keep `NotoSans-Regular.ttf` and `NotoSansCJKsc-Regular.otf` byte-identical in the helper and install trees.
   Preserve source mirrors as described in CONTRIBUTING.md.
3. Keep player settings, layouts, notebooks, custom images, exports, logs and
   backups out of the install tree. Only the six default images explicitly listed
   in `release-config.json` are allowed under `custom_images/`. The atlas generator
   lives at `tools/pack_icon_atlas.py`; run it from the intended atlas input folder.
4. Run these checks from this repository root, using a fresh output directory:

   ```powershell
   python -m unittest discover -s tests/release -v
   python tools/package_release.py --version v7.6b --output build/v7.6b-review
   ```

   The command checks binary mirrors, required helpers/font, archive paths and CRC,
   rejects player data and symlinks, and writes the ZIP plus a manifest of hashes.
   It never installs the mod. It refuses to overwrite an existing output. Textual
   runtime assets (`.json`, `.txt`, `.svg`) use LF newlines in the ZIP, including
   when an older Windows checkout retains CRLF. Binary bytes are preserved.
   With identical content, the ZIP bytes are reproducible across Windows/Linux.
5. Add `release-notes/<version>.md` using the template below. GitHub uses the full
   notes. The publisher uses the opening summary for the Nexus/Vortex file
   description and shortens it to 255 characters when needed.
   You can keep your personal ZIP in the local source folder and use it to stage
   the package. Git ignores untracked root `SolarFlare_*.zip` files. The workflow
   packages the reviewed install tree and attaches the validated ZIP to Releases.
   Commit the reviewed binaries, assets, source and notes. Merge the reviewed change
   into `live`, wait for validation, then create and push the release tag on that
   exact commit. The tag must include this release tooling. Do not move a published
   tag or reuse a published version.

## Review branches

Use one branch per update, then merge the reviewed change into `live` after validation. GitHub automatically removes a pull request head branch after merging. Keep release tags as the durable reference for published versions.

## Patch notes template

Use the version from the release tag and name the main changes in the title.
Keep the summary focused on what changed, why, and what players gain. Add one
section per change or feature, with short bullets for the details.

```markdown
# Solar Flare <version> – <Patch or Update Focus>
## [GitHub](https://github.com/Flambeau-Phoenix/SolarFlare-Beta/releases/tag/<version>) || [Vortex](https://www.nexusmods.com/farever/mods/12?tab=files)

# <Patch or Update Focus>
A brief summary of what changed, why it changed, and what players gain.

## <New or Updated Feature>
- Describe the change from the player's point of view.
```

## Publish

Run **Validate and publish SolarFlare** from `live`, with the existing reviewed
tag in **version**. The workflow:

1. Checks out that tag, runs failure-path tests, packages it once and retains the
   ZIP/manifest as a workflow artifact.
2. Verifies the fixed Nexus file belongs to SolarFlare, rejects a version already
   on Nexus, verifies artifact hashes/tag identity and rejects an existing GitHub
   release. Missing credentials fail before publication.
3. Creates a GitHub draft containing that exact ZIP and its manifest.
4. Uses the pinned official Nexus upload action to add a **Main** version to the
   existing chain. It archives the previous version, enables manager downloads,
   marks the new Main file as primary, and updates the page's version field.
5. Reads back Nexus's file ID, version, stable name, category, manager-download
   flag and primary-download status, then publishes the GitHub draft. The manifest records the source commit
   and archive/member SHA-256 values.

The only credential is the repository Actions secret `NEXUS_MODS_API_KEY`, sourced
from the agent secrets broker. Never put it in files or workflow output. No Nexus
target variables are needed: the checked-in configuration is authoritative.
The workflow serializes publishers for the single persistent file.

## Mirror the published release to Forgejo

Fast-forward Forgejo's `live` branch to the reviewed GitHub commit. After GitHub and Nexus publication succeeds, run **Mirror verified SolarFlare release** from Forgejo Actions on `live` with the published version. The Forgejo runner needs Python 3.10 or later, Git, access to the local Forgejo instance, and outbound access to GitHub. Use the repository's Forgejo runner with the `ubuntu-latest` label.

The workflow downloads the published GitHub ZIP and manifest, checks the tag commit and ZIP hash, and verifies the package. It creates a corresponding Forgejo tag and draft when needed, uploads and verifies both files, and publishes the draft. A repeat checks the existing files and can finish a partial draft. A different tag target or different attachment bytes require inspection.

For a manual retry from a LAN checkout, use `python tools/mirror_forgejo_release.py <version> --server <Forgejo URL> --repository <owner/repository>` with `FORGEJO_TOKEN` supplied by the approved secret provider.

## Partial failure and recovery

An upload can succeed before a later step fails. **Do not rerun the publisher
blindly.** Inspect Nexus file `8309172`, its versions and the GitHub draft first.
Keep the original workflow artifact and manifest. If Nexus already has the intended
version, verify its identity and metadata with `tools/check_nexus_release.py verify`
(pass the returned version ID and use the credential through the environment),
then finish publishing the existing GitHub draft. Do not upload the same version
again. If only a draft exists, establish that Nexus has no such version before
resuming the missing step manually. An ambiguous response requires readback, not
another upload. Resolve any mismatch before publishing the GitHub release.

Existing Vortex installations can retain a cached installation name. Renaming the
Nexus group does not rewrite a user's saved Vortex row. Ask users to check for
updates; the repaired v6.6b/v6.7b predecessor links lead to the current v7.x chain.
This workflow does not retroactively replace old archives or fix an unrelated
native startup failure.
