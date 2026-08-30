{
  "summary": "Research whether a LineageOS GSI can replace the phh Go GSI on a MT8183 A12-vendor tablet",
  "agentCount": 5,
  "logs": [
    "research done: repo=high, compat=high, mtk=medium, mechanics=high"
  ],
  "result": {
    "synthesis": "# Can you flash LineageOS on the Cwowdefu P12W?\n\n## 1. VERDICT — **Yes, with caveats — but not the build you asked about**\n\nLineageOS is genuinely flashable on this tablet, and there is a variant that drops into your **existing** `system_a` with **no resize, no fastbootd, no metadata edit** — the same `mtk wo 0x3c100000` command you have already run successfully.\n\nBut `MisterZtr/LineageOS_gsi` is **the wrong source for this specific device**, and three of the four research reports were too optimistic about it. I checked its build config directly this session and found a hard blocker they missed (§2b). Use **AndyYan's `lineage-20-td`** instead.\n\nTwo things you should know before anything else:\n\n- **You do not need LineageOS to fix recents.** The recents button is dead purely because you are on the *Go* variant. The exact non-Go sibling of your current image exists and fits. See §6.\n- **Your project's own `docs/04-findings.md` §7 outranks the research reports on VNDK.** I re-ran its check and confirmed it: `firmware/gsi_td_arm64ab.img` (TrebleDroid A15) contains **zero** `com.android.vndk.*` APEXes; `work/gsi_nouv.img` (your running A12) contains `com.android.vndk.current.apex`, which *is* v31. That measurement beats the `compat` report's documentation-based reassurance.\n\n---\n\n## 2. Which image, and where\n\n### 2a. Measurements I took this session (not quoted from the reports)\n\nI parsed the `.xz` index / gzip ISIZE over HTTP range requests and **validated the parser against two files already on your disk** (`v402 gogapps → 2,427,691,008`, matching `work/gsi_nouv.img` byte-for-byte; `ci-20250415 → 2,147,311,616`, matching `firmware/gsi_td_arm64ab.img`). These numbers are exact.\n\n| Candidate | Uncompressed bytes | vs `system_a` = 2,427,691,008 |\n|---|---|---|\n| **LOS 20-td `arm64_bvS`** (A13) | **2,244,476,928** | **fits, 183 MB spare** |\n| LOS 20-td `arm64_bvS-vndklite` | 2,257,534,976 | fits |\n| **phh v402 `vanilla`** (A12) | **1,796,673,536** | **fits, 631 MB spare** |\n| phh v416 `vanilla` (A12) | 1,815,252,992 | fits |\n| LOS 21-td `arm64_bvS` (A14) | 2,438,336,512 | over by **10.2 MB** (needs resize) |\n| phh v402 `gapps` | 2,669,117,440 | over by 241 MB |\n| LOS 20-td `bgN-signed` (gapps) | 2,805,805,056 | over by 378 MB |\n| LOS 21-td `bgN-signed` | 3,090,542,592 | over by 663 MB |\n| MisterZtr LOS 23.2 VANILLA-EXT4 | 2,733,260,800 (per `repo` report) | over by 306 MB |\n\n`lpdump work/super_meta.bin` confirms the `mechanics` report exactly: `system_a` is sectors 2048..4743632, and **contiguous** growth is capped at **3,478,126,592 B** by `system_b` at sector 6795264. Everything above fits under that ceiling — so nothing here is impossible, it is only a question of how much new machinery you introduce.\n\nIncidental but useful provenance: your running GSI is **phhusson/treble_experimentations `v402`, asset `system-squeak-arm64-ab-gogapps.img.xz`** (861,047,604 B, published 2022-02-08 — matching the `220208` in your fingerprint). And `system_a` being *exactly* the image size is strong evidence that a previous `fastboot flash system` already resized it — i.e. fastbootd resize has worked on this hardware.\n\n### 2b. Why NOT MisterZtr — four independent reasons\n\n**(i) The VNDK number is 30, not 31.** I read the actual patch:\n\n```\npatches/personal/device_phh_treble/0005-base-providing-a-choice-of-additional-vndk-to-build-.patch\n-PRODUCT_EXTRA_VNDK_VERSIONS += 28 29\n+PRODUCT_EXTRA_VNDK_VERSIONS += 30\n```\n\nThat is a **replacement, not an addition**. The `compat` report read the changelog line \"Added support for Android 11 vendors\" and concluded a VNDK 31 vendor is \"comfortably inside the supported range\". It is not — Android 11 *is* VNDK 30, and 30 is the only extra snapshot that patch requests. Your vendor declares `ro.vndk.version=31` (I re-read it from `work/vendor_or0.img/build.prop`). I also confirmed `PRODUCT_EXTRA_VNDK_VERSIONS` appears nowhere else in the phh/TrebleDroid product tree or in `android_vendor_lineage/config/common.mk`, and is absent from AOSP's `base_system.mk`/`generic_system.mk` — it only lives in `gsi_release.mk`, which phh-family builds do not inherit. So `/apex/com.android.vndk.v31` will not exist in that image.\n\n**(ii) The `gles` escape hatch does not exist on Android 15/16.** This is new and none of the reports caught it. `frameworks/native/libs/renderengine/gl/` returns **200 on android13-release and android14-release, 404 on android15-release** — the legacy GLES RenderEngine was deleted. Your `debug.renderengine.backend=gles` fix (`docs/04-findings.md` §3 — the one keeping SurfaceFlinger from dying on every Home press) is **unselectable on LineageOS 22/23**. If the skiagl capture crash reproduces there, your only remaining lever is `skiavk` (Vulkan on Mali-G72, untested on a 4.19 MTK vendor).\n\n**(iii) It requires a resize.** 2.73 GB > 2.43 GB. That means fastbootd (unverified since session 10) or a metadata rewrite — a second new variable stacked on an already-risky version jump.\n\n**(iv) It only builds A15/A16.** There is no LineageOS 19.1/20/21 there at all, so the repo cannot offer you a conservative option even if you want one.\n\n### 2c. Recommended download\n\n**LineageOS 20 (Android 13), TrebleDroid patchset, arm64 A/B vanilla + phh SuperUser:**\n\n```\nhttps://sourceforge.net/projects/andyyan-gsi/files/lineage-20-td/lineage-20.0-20251021-UNOFFICIAL-arm64_bvS.img.gz/download\n997,826,819 B compressed  ->  2,244,476,928 B raw\n```\n\nWhy this one: it fits `system_a` untouched; `-td` carries the *full* TrebleDroid patchset (AndyYan's own words: better compatibility with legacy devices, vs. the \"light\" builds); it is `b` (A/B) + `v` (vanilla, so **Trebuchet with QuickStep**) + `S` (phh su, matching your current `boS`); it keeps the `gles` backend available; and it is only one Android version above your vendor. Your own `docs/04-findings.md` §7 table already independently rates LOS 20 as **\"Safest\"**.\n\n---\n\n## 3. Flashing plan\n\nRespecting rule 3 (one change per flash) and keeping a rollback at every step.\n\n**Step 0 — clear the pending change first.** `STATUS.md` says the next action is `work/vendor_gles.img`. Do that *before* the GSI swap. Otherwise the Home button restarts the UI on every press, which will corrupt your judgement of the new launcher — and Home/recents is precisely what you're evaluating.\n\n```bash\nmtk wo 0x111400000 0x25A15000 work/vendor_gles.img --preloader firmware/preloader_gfh.bin\n# boot, confirm launcher + Home button no longer restarts the UI\n```\n\n**Step 1 — capture rollback state (cheap, do it anyway).**\n\n```bash\nmtk ro 0x3c000000 0x100000 work/super_meta_pre.bin --preloader firmware/preloader_gfh.bin\nlpdump work/super_meta_pre.bin        # diff against work/super_meta.bin (2026-08-28, now stale)\n```\n\n**Step 2 — prepare and gate the image offline (device untouched).**\n\n```bash\ngzip -d lineage-20.0-20251021-UNOFFICIAL-arm64_bvS.img.gz\nwc -c < lineage-20.0-*.img            # must read 2244476928\nod -An -tx1 -N4 lineage-20.0-*.img    # 3a ff 26 ed = sparse -> simg2img first; otherwise raw\ndebugfs -R \"ls /system/apex\" lineage-20.0-*.img | tr ' ' '\\n' | grep -i vndk\n```\n\nOn that last line, **expect it to come back empty** — I have now established that no TrebleDroid-family A13+ build ships a v31 snapshot. That is the known, accepted risk of this route, not a reason to abort. If it *does* print a `v31`, that is a pleasant surprise and materially de-risks the flash.\n\n**Step 3 — flash. One raw write, proven command, no resize.**\n\n```bash\nmtk wo 0x3c100000 0x85C00000 lineage-20.0-*.img --preloader firmware/preloader_gfh.bin\n```\n\n`0x85C00000` = 2,244,476,928, the exact image size. **Never pass a length larger than the file or larger than `0x90b3a000`** — the `mechanics` report is right that `mtk wo` does `min(fsize, length)` with no partition-boundary check, so an oversized length would run into the free hole and eventually `system_b`/`vendor_a`.\n\n**Step 4 — wipe `/data` in the same session.** Mandatory here: SDK 31 → 33, phh test-keys → LineageOS keys, every system package changes signer at once. Use **recovery's Format data / factory reset**, not `fastboot -w` — on this device `/metadata` is `md_udc` and the GPT partition literally named `metadata` is a decoy that `-w` would format instead (an early session already made that mistake).\n\n**Step 5 — boot and triage.**\n\n```bash\nadb shell getprop sys.boot_completed\nadb shell settings put global restricted_networking_mode 0   # do this immediately; see risk #2\nadb shell 'ls -Z /vendor/etc/fstab.mt8788'                   # must NOT say unlabeled\nadb logcat -d | grep -iE 'avc: denied|vndk|CANNOT LINK'\n```\n\nIf it does not boot: read the BCB first (`mtk ro 0x108000 0x80000 work/para_now.bin`) — one read instead of one flash.\n\n**Step 6 — rollback, if needed.** Single command, ~4 minutes, no metadata to undo because nothing was resized:\n\n```bash\nmtk wo 0x3c100000 0x90b3a000 work/gsi_nouv.img --preloader firmware/preloader_gfh.bin\n```\n\n`work/vendor_or0.img` / `work/vendor_gles.img` stay flashed throughout — `vendor_a` lives at sector 6987776, far from anything you touch.\n\n**If LOS 20 fails and you still want LineageOS:** the next rung is `lineage-21-td arm64_bvS` (A14, 2,438,336,512 B — only 10.2 MB over, so a `fastboot resize-logical-partition system_a 2438336512` then flash). A worthwhile cheap second attempt is `lineage-20-td arm64_bvS-vndklite` (2,257,534,976 B, still fits): vndklite images relax exactly the VNDK namespace separation that is the suspected failure mode here. The `compat` report says you don't need vndklite, and it is right about *why* (your vendor isn't `ro.vndk.lite`) — but as a fallback for a missing v31 snapshot it is a sensible free shot.\n\n---\n\n## 4. Risks, ranked\n\n1. **No-boot from the missing VNDK 31 snapshot.** *Likely-ish, unquantifiable.* Verified: phh/TrebleDroid A13+ products request only VNDK 28/29 (MisterZtr: 30), never 31, and your locally-held A15 image has none at all. What actually happens is decided by `linkerconfig` at boot: either it falls back to a VNDK-less vendor namespace (works, mostly) or vendor HALs fail with `CANNOT LINK`. Failure signature is the one you already know intimately — boot animation loops, `sys.boot_completed` never set, a HAL missing from `lshal`. **Fully recoverable** by Step 6. Risk rises sharply with Android version: near-zero on A12, moderate on A13, high on A15/A16.\n2. **No internet in apps despite Wi-Fi \"connected\" (MediaTek BPF bug, ALPS05247589).** *Likely.* Your kernel 4.19.191 is squarely in the affected range, and LineageOS turns Restricted Networking Mode on by default. Signature: `ping` works from `adb shell`, no app has internet. Fix attempt 1 is the `settings put global restricted_networking_mode 0` line in Step 5. **Do not** reach for `mtk-bpf-patcher` on `boot.img` — your `boot_a` carries the adb_keys patch, and at least one user bricked doing exactly that.\n3. **Wi-Fi generally.** Already an open unknown — `docs/04-findings.md` §6 says \"Wifi is off in settings, that HAL is untested.\" So if Wi-Fi doesn't work after the swap, **you will not know whether the GSI caused it.** Strongly consider testing Wi-Fi on the *current* image first, so you have a baseline.\n4. **Bluetooth.** *Moderate.* The single closest real-world datapoint anywhere (Teclast T40S, also MT8183, also kernel 4.19.191) booted a MisterZtr GSI fine \"minus Bluetooth.\" Mitigation: phh Treble Settings → Bluetooth workaround → **Mediatek**, and force-disable A2DP offload.\n5. **SurfaceFlinger capture crash returning.** *Low on LOS 20, high-severity if it happens on A15/A16.* On A13/A14 `gles` is still there. On LOS 22/23 it is gone (verified above) and you would have no known fix.\n6. **Hardware video decode artifacts.** *Moderate.* Reported on an MT8768 tablet under LOS 23.2 (green/pink lines in Chrome/Instagram video). No MT8183 report either way.\n7. **Camera.** *Moderate, unknown.* No MT8183 datapoint. Try `persist.vendor.camera.HAL3.enabled` in Treble Settings if it force-closes.\n8. **Display orientation flipping back.** *Low.* `ro.surface_flinger.primary_display_orientation=ORIENTATION_0` lives in `/vendor/build.prop`, which you are not touching, and the prop is still honoured. Recoverable regardless.\n9. **Sensors / rotation / touch.** *Very low.* These come from the untouched vendor partition.\n\n**Not on this list: bricking.** Nothing in the recommended plan writes outside the `system_a` extent, touches GPT, `preloader`, `lk`, `boot`, `vendor_boot`, or the never-touch list. The realistic worst case is a non-booting tablet that one 4-minute raw write restores.\n\n---\n\n## 5. What you actually gain vs. the current phh Go GSI\n\nThe Go edition is not just \"a launcher without recents\" — it sets `ro.config.low_ram=true`, which on a 6 GB tablet costs you:\n\n- **Recents / Overview** (the stated motivation) — `Launcher3Go` ships no QuickStep at all; TrebleDroid's own `gapps-go.mk` carries the literal comment `#Launcher3Go has no recents support...?`\n- **Split-screen / multi-window** — disabled under low-RAM config\n- Task thumbnails, gesture navigation, larger heaps, and assorted Settings surfaces that low-RAM builds strip\n\nMoving to LineageOS 20 adds on top of that: **Trebuchet with QuickStep** (LineageOS aliases the AOSP `Launcher3QuickStep` target to `TrebuchetQuickStep`, so Overview is on by default), one Android version of security patches and app compatibility, and LineageOS's own feature set (Styles, Privacy Guard, per-app permissions hub).\n\n**What you lose:** the Play Store. Your current image is `gogapps`; both `phh vanilla` and `LOS 20-td bvS` are GApps-free. The GApps variants of both are 2.67–2.81 GB and therefore require a resize. That is a real regression to weigh — if Play Store matters more than the version bump, the honest sequencing is: prove the variant swap works with a fitting vanilla image first, *then* do one fastbootd flash of a GApps image as a separate, second experiment where the resize is the only new variable.\n\n---\n\n## 6. The honest alternative: just switch to the non-Go phh Android 12 GSI\n\n**Yes — and it is meaningfully safer than everything above.** If your goal is \"recents works and I keep the tablet booting,\" this is the correct move.\n\n```\nhttps://github.com/phhusson/treble_experimentations/releases/download/v402/system-squeak-arm64-ab-vanilla.img.xz\n600,432,996 B compressed  ->  1,796,673,536 B raw\n\nmtk wo 0x3c100000 0x6B180000 <img> --preloader firmware/preloader_gfh.bin\n```\n\nThis is not \"a similar build.\" It is **the sibling asset of the exact file you are running**, from the same tag, built the same day, from the same tree. Which means:\n\n- **VNDK gap: zero.** SDK 31, so `com.android.vndk.current.apex` *is* v31. The entire risk #1 above evaporates.\n- **Fits with 631 MB to spare** — no resize, no fastbootd, no metadata change, no new tooling.\n- **Same signing keys, same SDK** — you can plausibly *keep* `/data` (unlike the LineageOS route, where a wipe is mandatory), making this a genuinely one-variable experiment.\n- **`gles` backend intact**, orientation prop intact, vendor untouched.\n- **It has QuickStep**, which is the whole point — the AOSP `handheld_system_ext.mk` pulls in `Launcher3QuickStep` for every non-Go product.\n- Rollback is the same single command you'd use anyway.\n\nThe only thing you don't get is a newer Android version and LineageOS features.\n\n**My recommendation:** do the `vendor_gles` flash, then flash **phh v402 vanilla**. It answers your actual question (\"why doesn't recents work\") in one reversible write with essentially zero novel risk. If it boots and recents works, you have separated \"Go variant\" from \"everything else\" cleanly — and *then* `lineage-20-td arm64_bvS` becomes an informed, well-scoped follow-up experiment rather than a leap, because you'll know the non-Go swap mechanism works and any new failure is attributable to the version jump alone.\n\n---\n\n## 7. Where the reports disagree, and who I think is right\n\n- **`compat` says VNDK 31 is comfortably supported; your project docs and I say it isn't provided by these builds.** The `compat` report reasoned from AOSP documentation and MisterZtr's changelog — both real, but they describe AOSP's *official* GSI (`gsi_release.mk` does list `30 31 32 33 34` on android15/16-release). Community phh-family builds don't inherit that file. The measurement on your disk and the patch text settle it. **Project docs win.**\n- **`repo` and `compat` both treat MisterZtr's \"Android 11 vendor support\" as covering you.** Android 11 = VNDK 30. Your vendor is 31. The claim does not reach you, and the patch confirms it.\n- **`repo`'s and `compat`'s optimism about A16 QPR2 on a 4.19 kernel is unresolved**, and `repo` says so honestly (the XDA thread claiming A16 post-QPR0 needs kernel 5.0+ returned HTTP 403). The staging patch lowering `s/android-4.19` minlts to 4.19.127 is real and encouraging, but it is a *build-config* relaxation, not a boot confirmation.\n- **`mechanics` is the most reliable of the four** — I independently reproduced its `lpdump` numbers, its 3,478,126,592 B contiguous ceiling, and its `min(fsize, length)` warning about `mtk wo`. Its closing suggestion (test a non-Go phh A12 image first, smallest blast radius) is the correct call and I've adopted it.\n- **`mtk`'s ranking of failure modes (networking first, Bluetooth second) matches every other source** and I'd treat it as the operational risk list.\n- **One thing none of them found:** the GLES RenderEngine is gone from Android 15+, which removes your only known fix for the SurfaceFlinger capture crash. That alone would be enough to steer away from LineageOS 22/23 on this device.\n- **`fastbootd` reachability is genuinely unverified since session 10.** Every path I recommend avoids needing it. Don't discover it's broken while holding a half-flashed 2.7 GB image.",
    "reports": [
      {
        "key": "repo",
        "summary": "MisterZtr/LineageOS_gsi is a patches-and-build-scripts repo (no code beyond a `patches/` tree and `apply-patches.sh`), but it publishes prebuilt GSIs — hosted entirely on SourceForge, not GitHub (all 23 GitHub releases have zero attached assets). It only ever offered LineageOS 22.x (Android 15) and 23.x (Android 16); there is no 19.1/20/21 branch or build. A vanilla arm64 A/B build absolutely exists — the naming is `bvN4`/`bvNE`, and the `S` vs `N` letter you asked about is superuser, not A/B (the `b` prefix is what means A/B), so `bvS` does not and will not exist here because the builds ship with \"No inbuilt root\". For your device the only viable variant is VANILLA-EXT4: EROFS is hard-gated on kernel 5.4+ and you have 4.19.191. Critically, I read the 7z headers over HTTP range requests: the vanilla ext4 image is 2,733,260,800 bytes, which is 291.4 MiB larger than your current `system_a` (2,427,691,008), so a raw mtkclient write into the existing slot cannot fit — you need the fastbootd route that resizes the logical partition.",
        "findings": [
          {
            "claim": "The repo itself provides only build scripts and patches, not images. The entire tree on the default branch is: README.md, README-RU.md, patches/apply-patches.sh, and 314 .patch files under patches/trebledroid (191), patches/trebledroid-staging (95), patches/personal (28). Description: \"Script and patches for building Treble-Droid based LineageOS GSI\".",
            "evidence": "https://api.github.com/repos/MisterZtr/LineageOS_gsi/git/trees/lineage-23.2?recursive=1"
          },
          {
            "claim": "Prebuilt images ARE published, but zero are hosted on GitHub. I pulled all 23 releases via the API and every single one has assets: 0 — the download links live only in the release body text and point to SourceForge.",
            "evidence": "https://api.github.com/repos/MisterZtr/LineageOS_gsi/releases?per_page=100"
          },
          {
            "claim": "Only LineageOS 22.x (Android 15) and 23.x (Android 16) are offered. Branches are exactly: lineage-22.2, lineage-23.0, lineage-23.2. There is NO LineageOS 19.1 (A12), 20 (A13), or 21 (A14) — the repo was created 2024-12-12 starting at LineageOS 22.",
            "evidence": "https://api.github.com/repos/MisterZtr/LineageOS_gsi/branches"
          },
          {
            "claim": "SourceForge hosts only two relevant folders: LineageOS/Android 16 (24 files, 26.3 GB) and LineageOS/Android 15 (10 items, 9.6 GB). Plus a separate LineageOS/Android 16(native) folder. No Android 12/13/14 folders exist.",
            "evidence": "https://sourceforge.net/projects/misterztr-gsi/files/LineageOS/"
          },
          {
            "claim": "A vanilla arm64 A/B build exists. Build targets in the README are lineage_arm64_bvN4-bp4a-userdebug (vanilla ext4), lineage_arm64_bvNE (vanilla erofs), lineage_arm64_bgN4 (gapps ext4), lineage_arm64_bgNE (gapps erofs). Output directory is out/target/product/tdgsi_arm64_ab — \"_ab\" confirms A/B.",
            "evidence": "https://raw.githubusercontent.com/MisterZtr/LineageOS_gsi/lineage-23.2/README.md"
          },
          {
            "claim": "CORRECTION to the bvS/bgS assumption: in the phh naming scheme the trailing letter is superuser, not partition layout. phh FAQ legend: partition style x = \"b = a/b\" or \"a = a-only\"; apps y = \"g = gapps, o = gapps-go, v = vanilla, f = floss\"; superuser Z = \"N = no superuser, S = superuser included\". So bvN IS \"ARM64 A/B vanilla with no superuser\". MisterZtr appends 4 = ext4 and E = erofs.",
            "evidence": "https://github.com/phhusson/treble_experimentations/wiki/Frequently-asked-questions-(FAQ)"
          },
          {
            "claim": "There is therefore no bvS/bgS variant in this project by design — every release states \"No inbuilt root\" under Features. Your device's current \"treble_arm64_boS\" decodes as arm64 / gapps-go / superuser, which is exactly why you got Launcher3Go.",
            "evidence": "https://github.com/MisterZtr/LineageOS_gsi/releases/tag/v2026.05.24-lineage23.2"
          },
          {
            "claim": "Latest release is v2026.05.24-lineage23.2 (LineageOS 23.2, Android 16 QPR2), published 2026-05-24. Four SourceForge downloads with listed sizes: GAPPS-EROFS 1.2 GB (2.1 GB), GAPPS-EXT4 1.1 GB (3.2 GB), VANILLA-EROFS 1.0 GB (1.7 GB), VANILLA-EXT4 0.9 GB (2.5 GB). A MailRU Cloud mirror is also given: https://cloud.mail.ru/public/KRY1/GYGW6Q7Kt",
            "evidence": "https://api.github.com/repos/MisterZtr/LineageOS_gsi/releases (body of tag v2026.05.24-lineage23.2)"
          },
          {
            "claim": "Exact download URL for the build that fits your device profile: https://sourceforge.net/projects/misterztr-gsi/files/LineageOS/Android%2016/LineageOS-23.2-20260524-VANILLA-EXT4-GSI.7z/download — I confirmed Content-Length: 922022276 bytes (879.3 MiB) via HTTP HEAD after following the mirror redirects.",
            "evidence": "HTTP HEAD on https://sourceforge.net/projects/misterztr-gsi/files/LineageOS/Android%2016/LineageOS-23.2-20260524-VANILLA-EXT4-GSI.7z/download"
          },
          {
            "claim": "The archive contains exactly one file, named LineageOS-23.2-20260524-VANILLA-EXT4-GSI.img (not system.img). I read this from the 7z end-header via HTTP range requests — the header is uncompressed (kHeader 0x01), and the kName property (0x11, length 0x5b) decodes to that UTF-16LE string.",
            "evidence": "7z next-header bytes read via range request from the SourceForge mirror; kName field decoded"
          },
          {
            "claim": "SIZE PROBLEM — the uncompressed vanilla ext4 image is 2,733,260,800 bytes (2.546 GiB), decoded from the 7z kCodersUnPackSize field (0x0c f0 00 40 ea a2). Your system_a is 2,427,691,008 bytes (2.261 GiB). The image is 305,569,792 bytes (291.4 MiB) TOO BIG for the existing partition, so route (a) mtkclient raw write into the current system_a offset will not work without first growing the partition.",
            "evidence": "7z header decode of LineageOS-23.2-20260524-VANILLA-EXT4-GSI.7z (inference: comparison against the stated system_a size)"
          },
          {
            "claim": "Same probe for the other candidates: VANILLA-EROFS = 1,782,611,968 bytes (1.660 GiB, 7z 1,038,664,917); GAPPS-EXT4 = 3,446,353,920 bytes (3.210 GiB, 7z 1,167,859,370); LineageOS 22.2 VANILLA-EXT4 = 2,623,557,632 bytes (2.443 GiB, 7z 895,742,353); LineageOS 22.2 VANILLA-EROFS = 1,683,275,776 bytes (1.568 GiB). Note even the A15 vanilla ext4 overshoots system_a by ~186.8 MiB.",
            "evidence": "7z header decodes via HTTP range requests against sourceforge.net/projects/misterztr-gsi"
          },
          {
            "claim": "EROFS builds are ruled out for your hardware: every release states \"EROFS (Requires kernel 5.4+, and the corresponding fstab entries)\". Your kernel is 4.19.191. The EROFS variants would otherwise have been attractive since they fit inside system_a without resizing.",
            "evidence": "https://github.com/MisterZtr/LineageOS_gsi/releases/tag/v2026.05.24-lineage23.2"
          },
          {
            "claim": "STRONGEST device-specific signal found: a staging patch commit message reads \"Lower s/android-4.19 minlts from 4.19.191 to 4.19.127 for MediaTek devices that ship 4.19 kernels at earlier point releases.\" The 's/android-4.19' config set is precisely Android 12 vendor + kernel 4.19 — your exact combination, and it names your exact kernel version as the prior floor.",
            "evidence": "https://raw.githubusercontent.com/MisterZtr/LineageOS_gsi/lineage-23.2/patches/trebledroid-staging/platform_kernel_configs/0001-Restore-old-kernel-configs-and-lower-version-require.patch"
          },
          {
            "claim": "That same patch restores kernel config trees for P/4.4, Q/4.9, R/4.14, R/4.19, S/4.14 and S/4.19 that GrapheneOS had removed, explicitly \"required for GSI compatibility with vendor partitions that shipped with these older kernel versions\". Authored by Christopher A. Williamson (cawilliamson, RestlessOS), 2026-03-24 — so it is present in the 23.2 releases from 2026-04-18 onward, but NOT in the 23.0 or 22.x builds.",
            "evidence": "https://raw.githubusercontent.com/MisterZtr/LineageOS_gsi/lineage-23.2/patches/trebledroid-staging/platform_kernel_configs/0001-Restore-old-kernel-configs-and-lower-version-require.patch"
          },
          {
            "claim": "The staging patches are genuinely applied to release builds — apply-patches.sh runs apply_patch_dir on trebledroid, then trebledroid-staging, then personal. Other old-kernel patches in that set: bpfloader kernel-version gate relaxation, NetBpfLoad relaxing \"all kernel version and capability checks\", \"Restore old kernel support in init and libprocessgroup\", epoll_pwait2 fallback on <5.1 kernels, FUSE-BPF disable on kernels lacking it, GpuWork stall on kernels without gpu_work_period tracepoints.",
            "evidence": "https://raw.githubusercontent.com/MisterZtr/LineageOS_gsi/lineage-23.2/patches/apply-patches.sh"
          },
          {
            "claim": "The 2026-05-24 changelog explicitly adds \"support for Android 11 vendors\" (VNDK 30), and commit \"base: Enable VNDK 30 for all build types\" changed PRODUCT_EXTRA_VNDK_VERSIONS from \"28 29\" to \"30\". Since Android 11 vendors are supported, your Android 12 / VNDK 31 vendor is comfortably inside the supported range (inference, but a safe one).",
            "evidence": "https://raw.githubusercontent.com/MisterZtr/LineageOS_gsi/lineage-23.2/patches/personal/device_phh_treble/0005-base-providing-a-choice-of-additional-vndk-to-build-.patch"
          },
          {
            "claim": "Do NOT use the \"Android 16(native)\" folder. Its README states: \"Just native GSI LineageOS 23.2 A16 qpr2, without TrebleDroid patches\" and \"Requires a real vendor from Android 13 and kernel 5.10\". Files there are LineageOS-23.2-20260124-UNOFFICIAL-gsi_arm64_bvNE.7z (999.7 MB) and ...bgNE.7z (1.3 GB) — both EROFS-only and both disqualified twice over for your device.",
            "evidence": "https://master.dl.sourceforge.net/project/misterztr-gsi/LineageOS/Android%2016(native)/README.md"
          },
          {
            "claim": "Stated caveats on every release: \"For a/b devices only\" (you are A/B — fine), \"No inbuilt root\", \"All ext4 builds are fully rw\", and \"The build is provided as-is, user experience varies entirely based on how well the device manufacturer complied with Treble's requirements\". The maintainer also wrote: \"I'm primarily building a GSI for myself. I need exactly LineageOS base + EROFS. And I can't fix bugs on all kinds of devices.\"",
            "evidence": "https://api.github.com/repos/MisterZtr/LineageOS_gsi/releases (bodies of v2026.05.24-lineage23.2 and v2025.05.09)"
          },
          {
            "claim": "Known-broken hardware listed in release notes (23.0/22.2 era, 2025-10): \"No Internet connection on some devices\" and \"No working FOD/UDFPS\". The 23.2 releases (2026-04 onward) list no Known Issues section at all.",
            "evidence": "https://github.com/MisterZtr/LineageOS_gsi/releases/tag/v2025.10.25-lineage23.0"
          },
          {
            "claim": "MediaTek-specific issue reported by users: extremely loud audio on MTK devices, workaround is `pm enable org.lineageos.mediatek.incallservice`, which reportedly resets on every reboot. Other open MediaTek reports are all Goodix in-display fingerprint failures (discussions #111 Tecno Pova 6 Helio G99, #113 Redmi K80 Ultra MT6991, #99/#100 Infinix Zero 30) and an audio DSP/offload issue (#86). None of these are likely to affect a WiFi-only tablet with no FOD (inference).",
            "evidence": "https://github.com/MisterZtr/LineageOS_gsi/discussions/13"
          },
          {
            "claim": "Maintainer's own install flow matches the fastbootd route: flash vbmeta with --disable-verity --disable-verification, then `fastboot flash system <image>.img`, and \"If you encounter space errors, first delete the partition: fastboot delete-logical-partition product_a, then retry\" — i.e. he expects the image not to fit and tells you to free space in super.",
            "evidence": "https://github.com/MisterZtr/LineageOS_gsi/discussions/65"
          },
          {
            "claim": "Project is maintained but has been quiet ~3 months. Last commit and last release both 2026-05-24; repo pushed_at 2026-05-24T13:48:16Z (today is 2026-08-29). 521 stars, 52 forks, 2 open issues, not archived, no license file. Release cadence before this gap was roughly monthly. External contributors are active (cawilliamson/RestlessOS, harvey186), so this is a lull rather than abandonment (inference).",
            "evidence": "https://api.github.com/repos/MisterZtr/LineageOS_gsi"
          },
          {
            "claim": "Full LineageOS 23.2 vanilla is a normal (non-Go) build using Trebuchet, so the recents button and gesture navigation should work — which is the actual problem you are trying to solve. This is inference: no release note explicitly discusses recents or QuickStep.",
            "evidence": "inference"
          }
        ],
        "confidence": "high",
        "unknowns": [
          "Whether it actually boots on MT8183 / tb8788p1_64_wifi_k419 specifically. I found no first-party or community report for this SoC or board. The kernel-config patch names MediaTek 4.19 kernels explicitly, which is encouraging, but it is not a boot confirmation.",
          "Whether Android 16 QPR2 truly works on a 4.19 kernel in practice. A community claim surfaced in search that A16 GSIs past QPR0 require kernel 5.0-5.4+, which would disqualify 23.2. I could not verify it — the XDA thread (https://xdaforums.com/t/lineageos-23-android-16-gsi-instructions.4767423/) returns HTTP 403 to fetching. MisterZtr's staging patches appear designed to defeat exactly this gate, but the conflict is unresolved. If 23.2 fails to boot, the fallback ladder is 23.0 (2026-01-09, QPR0) then 22.2 (Android 15).",
          "Exactly how much free space is really available in super after resize. system_a 2.26 GiB + vendor_a ~602 MB + system_b ~93 MB is well under 6 GB, so ~2.9 GiB of headroom is implied and 2.546 GiB should fit — but I have not seen the actual partition table, and Virtual A/B snapshot/COW space may consume part of it.",
          "Whether fastbootd on this device will actually grow system_a on `fastboot flash system`. That is the documented behavior and the maintainer assumes it, but MediaTek fastbootd implementations vary; `fastboot delete-logical-partition product_a` may be needed first as he suggests.",
          "Whether VNDK 31 snapshots are actually shipped in the image. PRODUCT_EXTRA_VNDK_VERSIONS only adds 30, implying 31+ come from the LineageOS/AOSP base by default — I did not verify this against the base makefiles or by inspecting the image contents.",
          "No SHA/MD5 checksums are published for any release, so download integrity cannot be verified against a maintainer-provided hash.",
          "The repo has no LICENSE file, and the two open GitHub issues were not examined.",
          "I deliberately did not download the 922 MB image — only a few KB of 7z metadata via HTTP range requests. If you want the actual file pulled down, say so and I'll fetch it."
        ]
      },
      {
        "key": "compat",
        "summary": "An Android 12 / VNDK 31 vendor is comfortably inside the supported Treble window for every current LineageOS GSI: the rule is \"GSI Android version >= the version the device shipped with\", and MisterZtr's own LineageOS 23.2 (Android 16) release notes state it added support for Android 11 vendors, so a VNDK 31 vendor is one generation newer than their floor. LineageOS 19.1/20/21/22/23 are all rule-legal; 22.2 (A15) or 23.2 (A16) are the only actively-built ones. Recents is a non-issue: LineageOS builds TrebuchetQuickStep and satisfies AOSP's Launcher3QuickStep dependency with it, so Overview works — the dead recents button is purely an artifact of the phh Go variant (\"o\" in treble_arm64_boS) pulling Launcher3Go/TrebuchetGo, which has no QuickStep. Two device-specific gotchas: this device must take the EXT4 variant, not EROFS (EROFS builds require kernel 5.4+ and this device is on 4.19.191), and system_a at 2.43 GB is too small for the 2.5 GB vanilla / 3.2 GB GApps EXT4 images, so fastbootd (not the mtkclient raw-offset write) is mandatory because only fastbootd can grow the logical partition. No vndklite variant is needed — this vendor is a full VNDK 31 vendor, not a VNDK-lite one.",
        "findings": [
          {
            "claim": "The governing Treble rule is stated verbatim by the TrebleDroid GSI wiki: \"Only use GSI images with an Android version that's higher or equal to the version of Android that came with your device.\" For an Android 12 vendor this makes LineageOS 19.1 (A12), 20 (A13), 21 (A14), 22 (A15) and 23 (A16) all rule-legal. There is no upper bound in the rule — newer GSI on older vendor is the supported direction; older GSI on newer vendor is the broken direction.",
            "evidence": "https://github.com/TrebleDroid/treble_experimentations/wiki/Generic-System-Image-%28GSI%29-list"
          },
          {
            "claim": "AOSP's FCM lifecycle confirms the window is wide enough: \"When Project Treble was announced, Android system images were built to be backward compatible with the previous three versions of vendor implementations (four total). To support longer device lifetimes, this span has increased to support the current and six previous FCM versions (seven total) for 202404 and beyond.\" The FCM table maps Android 12/S = FCM 6, 13/T = 7, 14/U = 8, 15/V = 202404, 16/B = 202504.",
            "evidence": "https://source.android.com/docs/core/architecture/vintf/fcm"
          },
          {
            "claim": "INFERENCE (arithmetic on the AOSP table above): an Android 16 framework (FCM 202504) supporting current + 6 previous covers 202504, 202404, 8, 7, 6, 5, 4 — i.e. down to Android 10. FCM 6 (Android 12) sits comfortably in the middle of that window, not at its edge. This device's vendor will not fall out of Treble support until roughly Android 18/19.",
            "evidence": "inference"
          },
          {
            "claim": "The concrete, vendor-facing confirmation for this exact case: MisterZtr's LineageOS 23.2 (Android 16 QPR2) release notes list \"Added support for Android 11 vendors\". An Android 12 / VNDK 31 vendor is one generation ABOVE their stated floor, so it is inside supported range for the newest LineageOS GSI they ship.",
            "evidence": "https://newreleases.io/project/github/MisterZtr/LineageOS_gsi/release/v2026.05.24-lineage23.2"
          },
          {
            "claim": "Android 15 deprecated VNDK, but GSIs still carry VNDK APEXes for older vendors. AOSP: \"GSI contains multiple versions of VNDK APEXes to support multiple versions of vendor images\", and the APEXes \"required to support existing vendor images\" are retained. ro.vndk.version and ro.product.vndk.version are only removed when the VENDOR partition itself is built for Android 15+ — which this device's Android 12 vendor is not.",
            "evidence": "https://source.android.com/docs/core/architecture/vndk"
          },
          {
            "claim": "The only VNDK versions actually dropped by MisterZtr's builds are 28 and 29, and only in the EROFS variant: \"In the EROFS version, vndk 28 and 29 have been cut out. Since devices with these vndk cannot support EROFS in any way\". VNDK 31 is not cut from any variant.",
            "evidence": "https://newreleases.io/project/github/MisterZtr/LineageOS_gsi/release/v2026.01.09-lineage23.0"
          },
          {
            "claim": "Where it actually breaks in practice is NOT the Android-version rule but per-HAL MediaTek regressions on newer GSIs. MisterZtr's own discussion tracker is dominated by MTK hardware faults on LineageOS 23.x: broken audio on MTK (\"Сломанное аудио на Android 16 (MTK malachite)\"), Goodix fingerprint failing to bind on MT6991, UDFPS broken on Helio G99. INFERENCE: this tablet has no fingerprint and no modem, so its exposed risk surface narrows to audio and camera HALs.",
            "evidence": "https://github.com/MisterZtr/LineageOS_gsi/discussions"
          },
          {
            "claim": "LineageOS 19.1 (A12) is version-legal — it exactly matches the vendor — and builds still exist (lineage-19.1-20250606-UNOFFICIAL-arm64_bvS.img.gz, 942.8 MB). But it is EOL upstream, last built 2025-06-06, and is the same Android version as the phh A12 GSI already installed. It gains nothing except a non-Go launcher.",
            "evidence": "https://sourceforge.net/projects/andyyan-gsi/files/lineage-19.x/"
          },
          {
            "claim": "There are TWO different naming schemes in play, and the repo the user asked about no longer uses the bvS one. Andy Yan / phh scheme is {arm|a64|arm64}_{a|b}{v|g|f|o}{N|S|Z}[-vndklite][-signed]. Real filenames confirm it: lineage-21.0-20250621-UNOFFICIAL-arm64_bvS.img.gz, ...arm64_bvS-vndklite.img.gz, ...arm64_bgN-signed.img.gz, ...a64_bvN.img.gz.",
            "evidence": "https://sourceforge.net/projects/andyyan-gsi/files/lineage-21-td/"
          },
          {
            "claim": "Legend, per Andy Yan's own SourceForge README: architecture arm (32-bit) / a64 (32-bit userspace with 64-bit binder) / arm64 (full 64-bit); partition scheme a = A-only (system-as-system) vs b = A/B (system-as-root); apps v = vanilla no GApps, g = GApps, o = Android Go; superuser N = none, S = PHH SuperUser; suffix vndklite = \"For VNDKLite devices, or for writeable /system on regular devices\", signed = \"Signed with maintainer's keys\".",
            "evidence": "https://sourceforge.net/projects/andyyan-gsi/files/lineage-21-td/"
          },
          {
            "claim": "For this device (arm64, A/B, dynamic partitions, full VNDK 31 vendor) the correct Andy Yan-scheme variant is arm64_bvS or arm64_bvN — arm64 not a64, b not a, NO vndklite suffix. This is confirmed empirically by the device already booting phh's treble_arm64_boS: the leading 'b' is already proven correct, and only the third letter ('o' = Go) needs to change to 'v' or 'g'.",
            "evidence": "inference, cross-checked against https://sourceforge.net/projects/andyyan-gsi/files/lineage-21-td/"
          },
          {
            "claim": "MisterZtr's LineageOS_gsi has abandoned the bvS filename convention. Build targets are lineage_arm64_bvNE-bp4a-userdebug (vanilla erofs), bvN4 (vanilla ext4), bgNE (gapps erofs), bgN4 (gapps ext4) — b = A/B, v/g = vanilla/gapps, N = no root, E = erofs, 4 = ext4 — but the released files are named LineageOS-23.2-20260524-VANILLA-EXT4-GSI.7z etc. There is no S (root) variant: \"No inbuilt root\".",
            "evidence": "https://github.com/MisterZtr/LineageOS_gsi and https://sourceforge.net/projects/misterztr-gsi/files/LineageOS/Android%2016/"
          },
          {
            "claim": "MisterZtr's images are explicitly A/B-only — \"For a/b devices only\" appears in every release note (23.2, 23.0, 22.2). This device is A/B, so it passes; an A-only device could not use these at all.",
            "evidence": "https://newreleases.io/project/github/MisterZtr/LineageOS_gsi/release/v2026.01.05-lineage22.2"
          },
          {
            "claim": "Only three branches exist in MisterZtr/LineageOS_gsi today: lineage-23.2 (May 2026), lineage-23.0 (Jan 2026), lineage-22.2 (Feb 2026). SourceForge hosts only \"Android 15\", \"Android 16\" and \"Android 16(native)\" folders. There is no LineageOS 19.1/20/21 build from this repo — for those the user must go to Andy Yan.",
            "evidence": "https://github.com/MisterZtr/LineageOS_gsi/branches/all and https://sourceforge.net/projects/misterztr-gsi/files/LineageOS/"
          },
          {
            "claim": "YES — LineageOS GSIs ship a launcher with working Recents/Overview. LineageOS/android_packages_apps_Trebuchet defines android_app modules \"Trebuchet\", \"TrebuchetQuickStep\", \"TrebuchetGo\" and \"TrebuchetQuickStepGo\", plus a phony target named \"Launcher3QuickStep\" that depends on TrebuchetQuickStep. The repo has a top-level quickstep/ directory (and separate go/ and src_no_quickstep/ paths for the Go build).",
            "evidence": "https://raw.githubusercontent.com/LineageOS/android_packages_apps_Trebuchet/lineage-22.2/Android.bp"
          },
          {
            "claim": "The dependency chain that makes it automatic: AOSP build/make/target/product/handheld_system_ext.mk contains PRODUCT_PACKAGES += AccessibilityMenu, AvatarPicker, Launcher3QuickStep, Provision, Settings, StorageManager, SystemUI, WallpaperCropper. Because LineageOS aliases Launcher3QuickStep -> TrebuchetQuickStep, any non-Go LineageOS product (GSI included) resolves the launcher to Trebuchet WITH QuickStep. Recents works out of the box.",
            "evidence": "https://android.googlesource.com/platform/build/+/refs/heads/main/target/product/handheld_system_ext.mk"
          },
          {
            "claim": "LineageOS vendor config enumerates the launcher choices as \"Launcher3 Launcher3Go Launcher3QuickStep Launcher3QuickStepGo\" in its package-existence enforcement check — confirming Go and non-Go are distinct build paths and that the Go path is the one without QuickStep.",
            "evidence": "https://raw.githubusercontent.com/LineageOS/android_vendor_lineage/lineage-22.2/config/common.mk"
          },
          {
            "claim": "Root cause of the current dead recents button is confirmed by the variant letter, not by anything device-specific: 'o' in phh's treble_arm64_boS means Android Go per the published variant legend, and Go builds substitute Launcher3Go/TrebuchetGo, which has no quickstep. Switching to any 'v' or 'g' variant of the same Android version would fix recents without changing Android version at all.",
            "evidence": "https://sourceforge.net/projects/andyyan-gsi/files/lineage-21-td/ (variant legend: o = Android Go)"
          },
          {
            "claim": "CAVEAT on recents: LineageOS has a filed bug \"Trebuchet crashes everytime you press the recents/overview button\" (issue #8681). This is a specific regression, not the general state — Trebuchet's QuickStep is the standard, shipped, working Overview implementation. Third-party launchers on LineageOS are the more common source of broken recents/gesture animations.",
            "evidence": "https://gitlab.com/LineageOS/issues/android/-/issues/8681"
          },
          {
            "claim": "NO — this device does not need vndklite, and vndklite has nothing to do with MediaTek. vndklite is selected by the vendor property ro.vndk.lite: if true, the dynamic linker loads /system/etc/ld.config.vndk_lite.txt instead of ld.config.<version>.txt. It exists for vendors NOT built with BOARD_VNDK_VERSION — i.e. pre-Treble devices force-upgraded to Android 9, whose vendor partition never got a proper VNDK namespace layout.",
            "evidence": "https://source.android.com/docs/core/architecture/vndk"
          },
          {
            "claim": "This device's vendor is the opposite case: a natively-built Android 12 vendor declaring ro.vndk.version=31 / first_api_level 31. It gets the normal ld.config.31.txt namespace path. TrebleDroid's rule \"If your device uses VNDKLite, only use VNDKLite GSIs\" is conditional and does not fire here. Verify locally with: getprop ro.vndk.lite (expect empty/false) and getprop ro.vndk.version (expect 31).",
            "evidence": "https://github.com/TrebleDroid/treble_experimentations/wiki/Generic-System-Image-%28GSI%29-list"
          },
          {
            "claim": "The OTHER reason people reach for vndklite — a writable /system for Magisk/module work — is already covered without it on MisterZtr builds: \"All ext4 builds are fully rw\". MisterZtr ships no vndklite variant at all. Andy Yan does ship arm64_bvS-vndklite for LineageOS 19.x/20/21 if a rw /system is wanted on those older versions.",
            "evidence": "https://newreleases.io/project/github/MisterZtr/LineageOS_gsi/release/v2026.01.05-lineage22.2"
          },
          {
            "claim": "FAILURE RISK 1 — EROFS will not work on this device. MisterZtr's EROFS variants \"Require kernel 5.4+, and the corresponding fstab entries\". This device's kernel is 4.19.191. EROFS was merged into 4.19 only as a staging driver and was promoted out of staging in Linux 5.4. MUST pick the EXT4 variant. (Optional check: cat /proc/filesystems | grep erofs — MediaTek did backport EROFS to some 4.19 trees, but the on-disk lz4hc format used by these builds may still be unreadable by a staging-era driver.)",
            "evidence": "https://newreleases.io/project/github/MisterZtr/LineageOS_gsi/release/v2026.01.05-lineage22.2 and https://www.phoronix.com/news/Linux-4.19-EROFS-Staging"
          },
          {
            "claim": "FAILURE RISK 2 — system_a is too small as-is. Published uncompressed sizes: LineageOS 23.2 VANILLA-EXT4 = 2.5 GB, GAPPS-EXT4 = 3.2 GB, VANILLA-EROFS = 1.7 GB, GAPPS-EROFS = 2.1 GB; LineageOS 22.2 VANILLA-EXT4 = 2.4 GB, GAPPS-EXT4 = 3.1 GB. The device's system_a is 2,427,691,008 bytes = 2.43 GB decimal. Every EXT4 build therefore requires system_a to be GROWN before or during flashing.",
            "evidence": "https://newreleases.io/project/github/MisterZtr/LineageOS_gsi/release/v2026.05.24-lineage23.2 and https://newreleases.io/project/github/MisterZtr/LineageOS_gsi/release/v2026.01.05-lineage22.2"
          },
          {
            "claim": "CONSEQUENCE — flashing route (a), the mtkclient raw write to a fixed super offset, CANNOT be used for these images. A raw write cannot resize a logical partition inside super, so a 2.5-3.2 GB payload written at the system_a offset would overrun into adjacent extents. Route (b) fastbootd is mandatory here, since fastbootd resizes the logical partition to fit. INFERENCE from the stated sizes and the two documented flashing routes.",
            "evidence": "inference"
          },
          {
            "claim": "Space arithmetic works out. INFERENCE from the given super layout: 6 GB super minus system_a 2.43 GB minus vendor_a ~0.60 GB minus system_b ~0.09 GB leaves roughly 2.9 GB free, so system_a can be grown to about 5.3 GB — enough for even the 3.2 GB GAPPS-EXT4 image. If fastbootd still reports insufficient space, the documented remedy is to drop unused logical partitions first: \"fastboot delete-logical-partition product_a\" (and system_b is likewise deletable).",
            "evidence": "inference, with remedy from https://github.com/MisterZtr/LineageOS_gsi/discussions/65"
          },
          {
            "claim": "REQUIREMENT ALREADY MET — AVB. The documented install procedure is fastboot flashing unlock, then \"fastboot --disable-verity --disable-verification flash vbmeta 'vbmeta.img'\", then \"fastboot flash system 'location/lineageOS.img'\", then wipe data/factory reset in recovery. This device already has vbmeta flags=3 (hashtree + verification disabled), so the vbmeta step is already done.",
            "evidence": "https://github.com/MisterZtr/LineageOS_gsi/discussions/65"
          },
          {
            "claim": "REQUIREMENT ALREADY MET — system-as-root. TrebleDroid: \"All images here require a System-as-Root ('A/B') partition style, unless otherwise specified through a column.\" This device is A/B and is already running a 'b' variant phh GSI, which proves the SAR boot path, the dynamic-partition fstab, and the AVB-disabled chain all work.",
            "evidence": "https://github.com/TrebleDroid/treble_experimentations/wiki/Generic-System-Image-%28GSI%29-list"
          },
          {
            "claim": "Fallback option if a LineageOS 22/23 GSI misbehaves on this MediaTek vendor: Andy Yan's lineage-21-td (Android 14, arm64_bvS, last built 2025-06-21) or lineage-20-td (Android 13, arm64_bvS, last built 2025-10-21). The \"-td\" builds carry the full TrebleDroid patchset which \"has better compatibility with legacy devices\", whereas \"light\" builds carry \"much fewer patches... first and foremost for modern devices\". Note Andy Yan has no lineage-22-td — only lineage-22-light, and its XDA thread is marked DISCONTINUED.",
            "evidence": "https://xdaforums.com/t/gsi-14-lineageos-21-pre-qpr2-light-trebledroid-based.4752540/ and https://sourceforge.net/projects/andyyan-gsi/files/lineage-20-td/"
          },
          {
            "claim": "Andy Yan's LineageOS 22 line dropped the a/b letter from filenames entirely: lineage-22.2-20250621-UNOFFICIAL-gsi_arm64_vN.img.gz and ...gsi_arm64_gN-signed.img.gz, with no bvS and no vndklite variants. So 'bvS' as a literal string only exists for LineageOS 21 and older; do not expect to find it for A15/A16.",
            "evidence": "https://sourceforge.net/projects/andyyan-gsi/files/lineage-22-light/"
          }
        ],
        "confidence": "high",
        "unknowns": [
          "The exact retained-VNDK-version cutoff in AOSP's Android 15 VNDK deprecation doc could not be read cleanly — the fetch rendered it as \"VNDK APEXes with VNDK version 14 or lower, which are required to support existing vendor images\", which is almost certainly a rendering artifact of \"34\" (Android 14). The practical answer is unaffected: MisterZtr's LineageOS 23.2 release note explicitly claims Android 11 vendor support, so VNDK 31 is covered. Worth re-reading source.android.com/docs/core/architecture/vndk directly in a browser if the exact number matters.",
          "Whether MediaTek backported EROFS into this specific 4.19.191 kernel, and whether that backport can read lz4hc-compressed EROFS images. Untested. Resolve on-device with `cat /proc/filesystems | grep erofs` and by checking the vendor fstab for an erofs entry — but EXT4 sidesteps the question entirely.",
          "No first-hand report found of anyone running a LineageOS GSI on an MT8183 / mt6771 / tb8788p1_64_wifi_k419 board. All MediaTek GSI evidence is from other MTK SoCs (MT6991, Helio G99, \"malachite\"). Audio and camera HAL behavior on this exact tablet under an A15/A16 GSI is unverified.",
          "The precise total size of the super partition (6 GB decimal vs 6 GiB) was not independently confirmed, so the ~2.9 GB free-space figure is arithmetic on the numbers supplied in the task, not a measurement. Confirm with `fastboot getvar super-partition-size` or lpdump before relying on it.",
          "Whether this device has a product_a logical partition at all (the task listed only system_a, system_b, vendor_a). If it does not exist, the documented `fastboot delete-logical-partition product_a` remedy is a no-op and system_b would be the partition to drop instead.",
          "Whether a pending Virtual A/B snapshot merge is currently outstanding on the device. If one is, fastbootd flashing can fail or the flash can be reverted on next boot. Not verifiable remotely.",
          "Whether MisterZtr's LineageOS 22.2/23.x builds ship any MediaTek-specific TrebleDroid patches (e.g. the historical MT6750 boot/UI workaround). The patches/ directory contents were not enumerated."
        ]
      },
      {
        "key": "mtk",
        "summary": "There is essentially no public record of anyone running a LineageOS GSI on an MT8183 / tb8788p1 tablet — XDA's mt8183 tag has one unrelated thread, and a July 2026 \"Flash LineageOS GSI on Chuwi Hipad Plus\" thread has zero replies. The one directly on-point report is a Teclast T40S (MT8183, Android 12, kernel 4.19.191 — the same kernel string as the target): Elixir 13/14 GSIs bootlooped, but MisterZtr's PixelOS GSI booted and worked \"minus Bluetooth\". The dominant, well-documented MTK failure is not a GSI bug at all: MediaTek's vendor kernel patch ALPS05247589 on 4.14/4.19 kernels breaks BPF array-map updates, producing \"Wi-Fi connected but no internet in any app\" (and no-boot on Android 13+ until builders reverted Google's tightened check). It cannot be fixed from the system image; it is worked around with `settings put global restricted_networking_mode 0` or fixed permanently with R0rt1z2's mtk-bpf-patcher on boot.img. TrebleDroid/phh-based builds (which both AndyYan's and MisterZtr's LineageOS GSIs are) are the more MTK-compatible choice; separately, the user's missing-recents complaint is a known property of the phh \"o\" (Go) variant, which TrebleDroid's own build file annotates \"Launcher3Go has no recents support...?\".",
        "findings": [
          {
            "claim": "An MT8183 tablet with kernel 4.19.191 (Teclast T40S, Android 12 base — the same SoC, kernel version and vendor generation as the target) bootlooped on Elixir 13/14 GSIs but booted and ran fine on MisterZtr's PixelOS GSI, with Bluetooth broken. User pasted /proc/version: 'Linux version 4.19.191 ... Thu Jun 1 23:55:30 CST 2023'. This is the single closest real-world datapoint found.",
            "evidence": "https://github.com/MisterZtr/PixelOS_gsi/issues/57 (comments by nickpapoutsis, 2024-05-14 and 2024-05-18)"
          },
          {
            "claim": "Teclast T40S is confirmed MT8183 / Android 12, 8GB+128GB — so the above report is genuinely MT8183-on-Android-12-vendor, not a mislabelled device.",
            "evidence": "https://www.devicespecifications.com/en/model/28885c77 and https://www.gizmochina.com/2023/06/01/teclast-t40s-tablet-launched/"
          },
          {
            "claim": "MT8183 tablet GSI experience is essentially undocumented. XDA's mt8183 tag returns only one thread (an Amazon Fire HD 10 2019 64-bit question). A dedicated thread 'Flash LineageOS GSI on Chuwi Hipad Plus' (MT8183, tb8788p1_64) opened 2026-07-09 has zero replies.",
            "evidence": "https://xdaforums.com/tags/mt8183/ ; https://xdaforums.com/t/flash-lineageos-gsi-on-chuwi-hipad-plus.4794360/"
          },
          {
            "claim": "Known bad outcome on a near-identical board: MUSTMAX TZM11 PRO, MT8183, bootloader 'tb8788p1_64_bsp_k419', Android 13, super = 0x180000000 (6 GB) — hard-bricked attempting GSI (no display, no adb/fastboot, only mtkclient responded), no stock ROM findable, thread received zero help. The getvar/GPT dumps in that post are a useful partition-layout reference for a sibling device.",
            "evidence": "https://xdaforums.com/t/bricked-bosss-mediatek-mt8183-chinese-tablet-with-ab-partition.4762602/"
          },
          {
            "claim": "THE canonical MTK GSI bug: a MediaTek vendor kernel patch (ALPS05247589) on kernel 4.14/4.19 adds an incorrect bounds check to array_map_update_elem that silently skips the memcpy, dropping BPF map writes. This breaks Android's BPF-based networking stack (firewall, per-app network permission). 'This cannot be fixed from the GSI — the bug is in the vendor kernel binary.'",
            "evidence": "https://github.com/cawilliamson/treble_restlessos/blob/android-16.2/README.md (Known Issues → MediaTek BPF bug); commit gist https://gist.github.com/R0rt1z2/8af7735c6c3802148fa4da61b3cba506"
          },
          {
            "claim": "Symptom signature of the MTK BPF bug: device boots, Wi-Fi associates, `ping`/`curl` work from adb shell, but no app (including system apps and SetupWizard) has internet. On some devices hotspot sharing still works. Since Android 13 it also caused outright no-boot (Google tightened the BPF check) until GSI builders reverted that.",
            "evidence": "AndyYan post #9, https://xdaforums.com/t/discontinued-gsi-13-lineageos-20-light.4509315/ ; https://github.com/phhusson/treble_experimentations/issues/2672"
          },
          {
            "claim": "Two fixes for the BPF bug, in order of risk: (1) `adb shell settings put global restricted_networking_mode 0` — LineageOS turns Restricted Networking Mode on by default, and with the kernel bug apps cannot be added to the allow list; (2) permanent: R0rt1z2's mtk-bpf-patcher, which NOPs the offending code in the kernel image so the memcpy runs. Tested on 4.14.x and 4.19.x kernels only.",
            "evidence": "https://github.com/R0rt1z2/mtk-bpf-patcher ; AndyYan post #9 at https://xdaforums.com/t/discontinued-gsi-13-lineageos-20-light.4509315/"
          },
          {
            "claim": "Caution on the kernel patcher: at least one user flashed an mtk-bpf-patcher output as boot.img, bricked, and had to restore stock boot via BROM. Backing up stock boot with mtkclient first was the advice given in-thread.",
            "evidence": "https://xdaforums.com/t/mtk-4-14-kernel-bpf-patching.4717277/ (posts #9-#14)"
          },
          {
            "claim": "'No Internet' is the single pinned discussion on the MisterZtr/LineageOS_gsi repo the user asked about, and the accepted diagnosis in that thread is the MTK BPF bug with mtk-bpf-patcher as the resolution.",
            "evidence": "https://github.com/MisterZtr/LineageOS_gsi/discussions/2"
          },
          {
            "claim": "Current MisterZtr LineageOS 23.2 builds (since v2026.04.18) are based on the RestlessOS patchset, which carries explicit BPF-failure fallbacks: 'bpfloader: also continue past vendor BPF load failure', 'move eBPF firewall fallback patch to trebledroid-staging', 'vold: use sdcardfs as fallback when FUSE BPF is unavailable', 'fix hotspot on spoofed-kver kernels: treat BPF load failures as non-fatal'. MisterZtr has cherry-picked at least the vold and tethering-DNS ones. So a current LOS GSI is more BPF-bug-tolerant than 2023-era builds.",
            "evidence": "https://api.github.com/search/commits?q=repo:cawilliamson/treble_restlessos+bpf ; https://github.com/MisterZtr/LineageOS_gsi/releases (v2026.04.18-lineage23.2 changelog)"
          },
          {
            "claim": "Ranked MTK-with-GSI breakage, most to least common, from the sources gathered: (1) networking / no-internet (BPF bug) — by far #1; (2) Bluetooth (audio, A2DP, pairing, service crashes) — phh ships a dedicated 'Bluetooth workaround → Mediatek' toggle purely for this; (3) camera (force-close / 'cannot connect to camera'); (4) telephony/VoLTE/IMS/incoming-call ringing — irrelevant on a Wi-Fi-only tablet; (5) hardware video decode / MediaCodec artifacts; (6) display brightness scaling; (7) audio routing / headset detection; (8) sensors & rotation — rarely reported broken, since they come from the untouched vendor partition.",
            "evidence": "Composite: https://customrombay.org/posts/gsi_roms/ ('these issues tend to affect Mediatek-powered devices more frequently than Qualcomm-powered ones'); https://github.com/MisterZtr/LineageOS_gsi/discussions/73 ; https://github.com/MisterZtr/LineageOS_gsi/discussions/105 ; https://github.com/phhusson/treble_experimentations/issues/2672"
          },
          {
            "claim": "Hardware video decode does break on MediaTek tablets under current LineageOS GSI: SM-T220 (Galaxy Tab A7 Lite, MT8768, PowerVR GE8320) on LineageOS 23.2 GSI shows green/pink vertical lines and corrupted frames in Chrome and Instagram video (YouTube unaffected); artifacts appear in screenshots, so it is decode not panel. Reported as a MediaCodec/GPU-driver issue; still unanswered.",
            "evidence": "https://github.com/MisterZtr/LineageOS_gsi/discussions/105"
          },
          {
            "claim": "Exact MTK-relevant phh/TrebleDroid Treble Settings toggles and the props they set: Bluetooth workaround 'Mediatek' → persist.sys.bt.unsupport.stdfeatures=000001 (features/states 00000000); Force-disable A2DP offload → persist.sys.phh.disable_a2dp_offload=1; Disable audio effects → persist.sys.phh.disable_audio_effects=1; alternative headset jack detection → persist.sys.overlay.devinputjack=true; backlight scale (AndyYan labels this the MediaTek one) → persist.sys.phh.backlight.scale=1; force Camera2 HAL3 → persist.vendor.camera.HAL3.enabled + persist.vendor.camera.eis.enable; camera timestamp source → persist.sys.phh.camera.force_timestampsource; FUSE storage layer → persist.sys.fflag.override.settings_fuse; force navbar → persist.sys.phh.mainkeys.",
            "evidence": "https://github.com/phhusson/treble_app/blob/master/app/src/main/java/me/phh/treble/app/Misc.kt and .../res/values/pref_misc.xml"
          },
          {
            "claim": "'Disable HW overlays' is NOT an MTK fix — it is a SurfaceFlinger debug transact (code 1008) and phh's own summary says it 'Eats more CPU and battery'. A validated MTK-tablet writeup lists it under 'Never' for a slow SoC. The genuinely MTK-specific perf toggles are 'Mediatek GED KPI support' (persist.sys.phh.mtk_ged_kpi), 'Disable SF GL backpressure', 'Disable SF HWC backpressure', and 'Disable FUSE storage layer' — all labelled 'might improve', to be A/B tested one at a time.",
            "evidence": "https://github.com/srnoth/galaxy-tab-a7-lite-lineageos/blob/main/docs/post-install-tweaks.md §3 ; https://github.com/phhusson/treble_app/blob/master/app/src/main/java/me/phh/treble/app/Misc.kt (enableHwcOverlay)"
          },
          {
            "claim": "Two Treble Settings options are destructive and should never be touched: 'Securize' (runs phh-securize.sh to strip root) and 'Remove Telephony Subsystem' (runs `rm -Rf /system/priv-app/TeleService` against a remounted /system — irreversible without reflashing the GSI). Use airplane mode instead of the latter.",
            "evidence": "https://github.com/srnoth/galaxy-tab-a7-lite-lineageos/blob/main/docs/post-install-tweaks.md §2-§3"
          },
          {
            "claim": "Best positive analog for a MediaTek tablet on kernel 4.19: Samsung Galaxy Tab A7 Lite (SM-T220/T225/T227U, MT8768T/mt6765) on a LineageOS 21 (Android 14) GSI — a full playbook validated on real hardware states 'Tier 1 alone gets you a fully working tablet', with Wi-Fi, camera, video recording, speakers, touchscreen and auto-rotation working. Known quirks are a LineageOS (not GSI) screen-wake loop when lock type is None, and the GSI hard-disabling adaptive brightness despite a working ambient light sensor.",
            "evidence": "https://github.com/srnoth/galaxy-tab-a7-lite-lineageos"
          },
          {
            "claim": "tb8788p1_64 is a shared MediaTek reference board across many cheap MT8183 tablets, not device-unique: Chuwi HiPad Plus official ROM is 'MT8183_O112H1LR_OTA_4096M_GMS_20210930-0952' for tb8788p1_64; MUSTMAX TZM11 PRO reports bootloader tb8788p1_64_bsp_k419; the target reports tb8788p1_64_wifi_k419. Sibling firmware is structurally similar but the wifi/bsp suffixes differ — the MUSTMAX owner tried cross-flashing sibling ROMs (Blackview Tab 11 WiFi, Chuwi HiPad Plus) and none worked.",
            "evidence": "https://romprovider.com/chuwi-hipad-plus-firmware-support/ ; https://xdaforums.com/t/bricked-bosss-mediatek-mt8183-chinese-tablet-with-ab-partition.4762602/"
          },
          {
            "claim": "No MT8183 or tb8788 device overlay exists in TrebleDroid's vendor_hardware_overlay — the whole MediaTek presence there is a single generic 'MTK-IMS' overlay plus per-brand phone entries (Blackview BV6900/BV9500Plus, Teclast M30, Lenovo phones). So no device-tuned framework overlay will be auto-applied on this board; whatever /vendor/overlay the factory shipped is all the device-specific tuning you get.",
            "evidence": "https://github.com/TrebleDroid/vendor_hardware_overlay (tree listing) ; overlay.mk package list"
          },
          {
            "claim": "Hard constraint for MisterZtr's builds on this device: the EROFS variants 'Require kernel 5.4+, and the corresponding fstab entries'. Target kernel is 4.19, so only the EXT4 variants are usable. EXT4 uncompressed sizes are ~2.5 GB (VANILLA) and ~3.2 GB (GAPPS), both larger than the current 2.26 GiB system_a — so a fastbootd logical-partition resize (or equivalent) is mandatory, not optional.",
            "evidence": "https://github.com/MisterZtr/LineageOS_gsi/releases (v2026.05.24-lineage23.2 Features + Download sizes)"
          },
          {
            "claim": "MisterZtr/LineageOS_gsi only ever shipped Android 15 (LOS 22.x, from Dec 2024) and Android 16 (LOS 23.x). There is no Android 13/14 build there. For an older, more conservative base on an Android 12 vendor, AndyYan's andyyan-gsi hosts LineageOS 21 pre-QPR2 (Android 14) TrebleDroid-based, built explicitly as a refuge because 'It started with A14 QPR2 and Google switching to trunk-based development, deprecating/refactoring too much code in the middle of an Android version cycle, breaking lots of devices.'",
            "evidence": "https://api.github.com/repos/MisterZtr/LineageOS_gsi/releases (23 releases, all lineage22.x/23.x) ; https://xdaforums.com/t/gsi-14-lineageos-21-pre-qpr2-light-trebledroid-based.4752540/"
          },
          {
            "claim": "Q5 answer — it is not phh vs LineageOS: the LineageOS GSIs people actually run (AndyYan TD-based, MisterZtr) are built ON the TrebleDroid patchset, which is the forward-port of phh's final patches (phh stopped after Android 12 / v415). The real compatibility axis is TrebleDroid/phh-based vs near-stock-AOSP 'Light': AndyYan states TD-based 'is built upon the full TrebleDroid patchset, and has better compatibility with legacy devices, Samsung, etc.', while Light 'includes much fewer patches'. For a quirky MTK tablet, pick a TD/phh-based build.",
            "evidence": "https://xdaforums.com/t/gsi-14-lineageos-21-pre-qpr2-light-trebledroid-based.4752540/ post #1 ; https://xdaforums.com/t/discontinued-gsi-13-lineageos-20-light.4509315/ post #1"
          },
          {
            "claim": "The user's missing-recents problem is a known property of the phh 'o' (Go GApps) variant, not an MTK issue. TrebleDroid's build file carries the literal comment '#Launcher3Go has no recents support...?' immediately above a line filtering Launcher3Go out of PRODUCT_PACKAGES — present on the android-12.0, 13.0, 14.0, 15.0 and 16.0 branches. Switching from an 'o' variant to a 'v' (vanilla) or 'g' (full GApps) variant is the direct fix. In phh naming, b=A/B, then v=vanilla / g=GApps / o=Go GApps / f=FLOSS+microG, then N=no su / S=with su.",
            "evidence": "https://raw.githubusercontent.com/TrebleDroid/device_phh_treble/android-12.0/gapps-go.mk ; https://droidwin.com/arm64-a64-bgn-bvn-bgs-vndklite-which-gsi-to-download/"
          },
          {
            "claim": "Current TrebleDroid release notes set expectations honestly: the Android 15 line lists known issues 'No Internet connection on some devices' and 'No working FOD/UDFPS'; the first Android 16 release says 'Just be happy if it boots. If more than just booting works, feel extremely lucky.'",
            "evidence": "https://github.com/TrebleDroid/treble_experimentations/releases (ci-20250415, ci-20250617)"
          },
          {
            "claim": "Google's own bar is met by this device: Android 16 GSI requires only a Treble-compliant device that originally launched with Android 9 (API 28) or higher and an unlocked bootloader. No VNDK or kernel-version requirement is stated. MisterZtr's v2026.05.24 changelog additionally says 'Added support for Android 11 vendors', so an Android 12 vendor is within the supported range.",
            "evidence": "https://developer.android.com/about/versions/16/gsi-release-notes ; https://github.com/MisterZtr/LineageOS_gsi/releases"
          },
          {
            "claim": "MT8183 is the tablet sibling of the Helio P60 (MT6771) — which is why the platform string reads mt6771 — and its GPU is Mali-G72 MP3. This matters because MediaTek GSI performance mods are often written for PowerVR-based MTK parts (MT8768/mt6765) or assume Mali; check which before applying any GPU tweak.",
            "evidence": "https://www.notebookcheck.com/Chuwi-HiPad-Plus.546656.0.html (MT8183, Mali-G72 MP3) ; https://github.com/srnoth/galaxy-tab-a7-lite-lineageos/blob/main/docs/post-install-tweaks.md ('GPU is PowerVR GE8320, not Mali. MediaTek performance mods often assume Mali')"
          },
          {
            "claim": "Inference (not directly sourced): sensors, rotation and Wi-Fi radio itself are the least likely things to break here, because a GSI replaces only /system while boot and vendor stay stock — the same reasoning the Tab A7 Lite playbook uses ('A GSI is system-only... any ROM-to-ROM difference is userspace'). The realistic risk list for this specific tablet is, in order: no-boot on a too-new GSI, MTK BPF no-internet, Bluetooth, camera, video-decode artifacts.",
            "evidence": "inference, grounded on https://github.com/srnoth/galaxy-tab-a7-lite-lineageos/blob/main/docs/post-install-tweaks.md §4-§5"
          },
          {
            "claim": "Practical pre-flight advice worth reusing: pull /vendor/overlay/FrameworkResOverlay.apk and decompile it before hand-authoring any framework resource — the factory brightness/rotation/navbar config is already on the device and is usually better than anything hand-written. Also, GSI builders ship ADB intentionally insecure and enabled on first boot precisely as a no-boot debugging failsafe.",
            "evidence": "https://github.com/srnoth/galaxy-tab-a7-lite-lineageos ; https://xdaforums.com/t/discontinued-gsi-13-lineageos-20-light.4509315/ post #3"
          }
        ],
        "confidence": "medium",
        "unknowns": [
          "Whether this specific tablet's kernel build actually contains the MTK BPF regression (ALPS05247589). It is in the affected 4.19.x range, but not every OEM kernel carries the patch and some later vendor bases merged the fix. Only an on-device test tells: boot a GSI, connect Wi-Fi, and check whether apps get internet while `ping` works from adb shell.",
          "Whether MisterZtr's LineageOS 23.2 (Android 16) boots at all on an Android 12 / VNDK 31 vendor with a 4.19 kernel on the tb8788p1 board. Nobody has publicly reported it. The only MT8183+4.19.191 datapoint is an Android 14-era PixelOS GSI from the same builder, which did boot.",
          "Whether the target's Go build genuinely ships Launcher3Go. TrebleDroid's gapps-go.mk filters Launcher3Go out on every branch including android-12.0, so if it is present, either the running image predates/differs from that tree, or the Go product base (low-RAM config) is suppressing QuickStep by another route. Worth confirming with `pm list packages | grep -i launcher` and `getprop ro.config.low_ram` before assuming a variant switch fixes it.",
          "Exact minimum system_a size needed after fastbootd resize. Release notes give compressed and uncompressed archive sizes (VANILLA-EXT4 ~2.5 GB, GAPPS-EXT4 ~3.2 GB) but not the raw sparse image size, and fastbootd resize behaviour on this MTK fastbootd implementation is unverified.",
          "Whether Bluetooth works. The one MT8183/4.19.191 report explicitly called out Bluetooth as broken on a working GSI, but did not say whether the phh 'Bluetooth workaround → Mediatek' toggle or force-disable-A2DP-offload was tried.",
          "Whether camera and hardware video decode work on this board. No MT8183 report exists either way; the nearest MediaTek-tablet evidence is split (camera fine on MT8768 Tab A7 Lite, camera crashing on MT8168 onn tablet, video-decode artifacts on MT8768 under LOS 23.2).",
          "No verified recovery path was found for a bricked tb8788p1_64_wifi tablet. The MUSTMAX owner could not locate stock firmware and cross-flashing sibling MT8183 ROMs failed. A full mtkclient partition backup before any write is the only insurance identified."
        ]
      },
      {
        "key": "mechanics",
        "summary": "The safe route is fastbootd: `fastboot flash system <img>` calls liblp's ResizePartition automatically, and liblp only ever appends extents from free space — it never relocates vendor_a — while fastbootd writes through the dm-linear mapper with an -EOVERFLOW guard, so it physically cannot overrun into vendor. super has 3,284,631,552 B free; system_a can grow to 3,478,126,592 B and still be a SINGLE contiguous extent at 0x3C100000, which keeps the mtkclient raw recipe valid. No vbmeta work is needed (flags=3 makes fs_mgr return kVerificationDisabled and skip dm-verity entirely), but /data must be wiped, and for MisterZtr's repo only the EXT4 builds are usable — EROFS is blocked twice over (kernel 4.19 < 5.4, and the vendor fstab has one system line and it says ext4).",
        "findings": [
          {
            "claim": "Exact free space in super, from lpdump on the local metadata capture: system_a 2048..4743632, then a 2,051,632-sector (1,050,435,584 B) hole, system_b 6795264..6986184, a 1,592-sector hole, vendor_a 6987776..8220840, then a 4,362,072-sector (2,233,380,864 B) tail. Total free = 6,415,296 sectors = 3,284,631,552 B (3.06 GiB).",
            "evidence": "lpdump /home/altair/Projects/cwowdefu-p12w/work/super_meta.bin (nixpkgs#android-tools), plus arithmetic against super size 6442450944 B"
          },
          {
            "claim": "THE KEY NUMBER: system_a can grow to 3,478,126,592 B (3.239 GiB) and remain ONE contiguous extent starting at sector 2048 — i.e. the existing raw recipe `mtk wo 0x3C100000 <newlen> <img>` still works, only the length changes. That ceiling is where the free hole ends at system_b's start (sector 6795264). Above it, system_a must take a second extent in the tail after vendor_a, and the single-offset raw write is no longer possible.",
            "evidence": "lpdump extents + liblp GrowPartition/ExtendFinalExtent behaviour (https://android.googlesource.com/platform/system/core/+/refs/heads/main/fs_mgr/liblp/builder.cpp)"
          },
          {
            "claim": "Option (a) is confirmed real: `fastboot flash <logical>` auto-resizes. do_flash contains `if (is_logical(pname)) { fb->ResizePartition(pname, std::to_string(buf.image_size)); }` — it resizes to exactly the image size (it also SHRINKS, which is how rollback restores the old geometry for free).",
            "evidence": "https://raw.githubusercontent.com/aosp-mirror/platform_system_core/main/fastboot/fastboot.cpp (do_flash)"
          },
          {
            "claim": "The resize cannot disturb vendor_a. liblp MetadataBuilder::GrowPartition computes free regions from all existing partitions and allocates only from unallocated space; it calls ExtendFinalExtent(partition, free_regions, sectors_needed) to stretch the last extent into adjacent free space, then appends new LinearExtents. No other partition is ever moved or reallocated.",
            "evidence": "https://android.googlesource.com/platform/system/core/+/refs/heads/main/fs_mgr/liblp/builder.cpp"
          },
          {
            "claim": "No group quota will block the resize. system_a is in group `default` with Maximum size: 0 bytes, and liblp's check is guarded by `if (group->maximum_size() > 0)` — a 0 maximum means unlimited, so the whole 3.06 GiB of free space is reachable.",
            "evidence": "lpdump work/super_meta.bin (Group table: default, Maximum size: 0 bytes) + builder.cpp group check"
          },
          {
            "claim": "fastbootd also has a hard overrun guard that the mtkclient route lacks: it opens the dm-linear mapper device for the logical partition and refuses oversized writes with `if (data.size() > block_device_size) { LOG(ERROR) << \"Cannot flash \" << data.size() << \" bytes to block device of size \" << block_device_size; return -EOVERFLOW; }`. It is structurally incapable of writing past system_a into vendor_a.",
            "evidence": "https://raw.githubusercontent.com/aosp-mirror/platform_system_core/main/fastboot/device/flashing.cpp"
          },
          {
            "claim": "VERDICT on Q1: (a) fastbootd is the safest by a wide margin — it is the only route with both bounds checking and correct metadata bookkeeping, it needs no offline tooling, it handles sparse and raw automatically, and it is proven on THIS device (fastbootd flashed a logical vendor image in 26 s, and the previous owner successfully ran create-logical-partition + flash system on it).",
            "evidence": "/home/altair/Projects/cwowdefu-p12w/docs/log/session-04-05.md:142 and docs/02-device.md brick forensics"
          },
          {
            "claim": "Option (b) lpmake rebuild is the WORST choice here, for a reason beyond write time: lpmake has no way to pin extents. It packs partitions contiguously in the order given, so a rebuilt super would relocate vendor_a away from sector 6987776 — invalidating the documented 0x111400000 offset and forcing you to rewrite the one pristine partition on the device. It also means a full 6 GB write.",
            "evidence": "lpmake CLI has only --partition name:attr:size:group with no offset argument (https://android.googlesource.com/platform/system/extras/+/master/partition_tools/README.md); vendor_a offset from docs/02-device.md"
          },
          {
            "claim": "A 6 GB raw super write IS feasible on this device but takes ~10 minutes at ~11 MB/s — 40x more exposure to the USB/PMIC mid-write failure that already corrupted boot_a once. It has been done successfully exactly once (work/custom_super.bin, 100%, \"Wrote work/custom_super.bin to sector 245760 with sector count 1572864\").",
            "evidence": "/home/altair/Projects/cwowdefu-p12w/logs/super_write.log (tail) and docs/01-access.md rule 3"
          },
          {
            "claim": "Option (c) needs splitting. `lpadd` is the wrong tool — it adds a partition (optionally with an embedded image) to a super.img/super_empty.img file offline; it does not resize an existing partition, and using it still means writing 6 GB back. `fastboot create-logical-partition` is delete+create: it WIPES the partition's contents and re-allocates from scratch — that is literally the command that destroyed product_a on this device. The safe explicit form is `fastboot resize-logical-partition system_a <bytes>`, which is exactly what `flash` calls internally.",
            "evidence": "https://android.googlesource.com/platform/system/extras/+/master/partition_tools/README.md ; https://source.android.com/docs/core/architecture/bootloader/fastbootd (\"Resizes the logical partition to the new size without changing its contents. Fails if there isn't enough space\") ; docs/02-device.md brick forensics"
          },
          {
            "claim": "After ANY resize, the mtkclient recipe in docs/02-device.md is stale and must be regenerated: re-read `mtk ro 0x3c000000 0x800000 work/super_meta_post.bin`, run lpdump on it, and recompute offset = 0x3C000000 + sector*512 and length = new size. Do not reuse 0x90B3A000.",
            "evidence": "inference from lpdump semantics (extent 'linear super 2048' -> 2048*512 = 0x100000 offset within super)"
          },
          {
            "claim": "Q2, step 1 — get the true uncompressed size WITHOUT extracting: `xz -lv file.img.xz` prints exact bytes. Verified locally: it reported 2,147,311,616 B for firmware/gsi_td_arm64ab.img.xz, matching the extracted file byte-for-byte. For MisterZtr's .7z use `7z l` (nixpkgs#p7zip). Do this BEFORE deciding resize vs no-resize.",
            "evidence": "local run: xz -lv /home/altair/Projects/cwowdefu-p12w/firmware/gsi_td_arm64ab.img.xz"
          },
          {
            "claim": "Q2, step 2 — sparse detection, verified on this project's own files: a raw ext4 GSI starts with 00 00 00 00 and has 53 ef at byte 0x438; an Android sparse image starts with 3a ff 26 ed (SPARSE_HEADER_MAGIC 0xed26ff3a little-endian). All three distributed GSIs here (gsi_a12_arm64ab, gsi_td_arm64ab, gsi_aosp_userdebug) are RAW; only work/gsi_a12_patched.img — which the project made with img2simg — is sparse. Check with `od -An -tx1 -N4 <img>` and `od -An -tx1 -j 1080 -N2 <img>`.",
            "evidence": "local od on firmware/*.img and work/gsi_a12_patched.img"
          },
          {
            "claim": "Q2, step 3 — conversion rule: for the mtkclient RAW-offset route a sparse image MUST be converted first (`simg2img in.img out.raw`, nixpkgs#android-tools) or you write a 4 KB sparse header onto system_a and nothing boots. For the fastbootd route NO conversion is needed either way — load_buf_fd calls sparse_file_import and falls back to FB_BUFFER_FD for raw, and it re-sparses/splits against the device's max-download-size on its own.",
            "evidence": "https://raw.githubusercontent.com/aosp-mirror/platform_system_core/main/fastboot/fastboot.cpp (load_buf_fd, get_sparse_limit, resparse_file)"
          },
          {
            "claim": "GSI images carry an AVB footer and hashtree, so the file is larger than the filesystem — plan sizes against the FILE size, not the fs size. Measured locally: gsi_a12_arm64ab.img has ext4 blocks=583325 x 4096 = 2,389,299,200 B of filesystem inside a 2,427,691,008 B file (38 MB of hashtree + vbmeta), with 'AVBf' present in the last 512 bytes. gsi_td_arm64ab.img: 2,113,343,488 B fs inside 2,147,311,616 B.",
            "evidence": "local od of ext4 superblock (s_blocks_count @0x404, s_log_block_size @0x418) and dd of the last 512 bytes"
          },
          {
            "claim": "DANGER, mtkclient raw route: `mtk wo <off> <len> <file>` does `length = min(fsize, length)` and then `length = min(length, plength)` where plength is the WHOLE UFS LU size (0x1dcb000000). There is no partition-boundary check at all. Two consequences: (1) passing a length smaller than the image SILENTLY TRUNCATES the write; (2) passing a length larger than the extent will happily overwrite the hole, system_b and vendor_a. The length argument must equal the image size AND be <= the extent size.",
            "evidence": "/nix/store/wqdv3b4m9pq4070bmcx9ichhljff7kxk-mtkclient-2.1.4.1/lib/python3.14/site-packages/mtkclient/Library/DA/xflash/xflash_lib.py lines 832-851 (device is XFLASH per .state)"
          },
          {
            "claim": "Q3 — NO, swapping the GSI requires no vbmeta change whatsoever. With vbmeta_a flags=3, libfs_avb sets status_ = AvbHandleStatus::kVerificationDisabled, and SetUpAvbHashtree returns kDisabled without ever calling LoadAvbHashtreeToEnableVerity — dm-verity setup is skipped entirely. The AOSP comment on that path is explicit: \"vbmeta struct in other partitions are NOT processed, including AVB HASH descriptor(s) and AVB HASHTREE descriptor(s).\"",
            "evidence": "https://raw.githubusercontent.com/aosp-mirror/platform_system_core/main/fs_mgr/libfs_avb/fs_avb.cpp ; flag bits from https://android.googlesource.com/platform/external/avb/+/refs/heads/main/libavb/avb_vbmeta_image.h (HASHTREE_DISABLED=1<<0, VERIFICATION_DISABLED=1<<1)"
          },
          {
            "claim": "The GSI-key mechanism in this vendor's fstab is therefore moot and needs no attention: the stock line is `system /system ext4 ro wait,slotselect,avb=vbmeta_system,logical,first_stage_mount,avb_keys=/avb/q-gsi.avbpubkey:/avb/r-gsi.avbpubkey:/avb/s-gsi.avbpubkey` — those are Google's GSI signing keys, which a LineageOS build would fail. The project already stripped avb=/avb_keys= anyway, and flags=3 short-circuits it regardless. Do NOT 'helpfully' flash the GSI's own vbmeta or run `fastboot --disable-verity --disable-verification flash vbmeta`: there is nothing to gain and flags=3 may be the OEM's stock value.",
            "evidence": "/home/altair/Projects/cwowdefu-p12w/work/fst.txt ; docs/05-eliminated.md (\"AVB on system: Stripped avb=/avb_keys=. No change.\") ; docs/02-device.md (pola125 BoardConfig.mk carries --flags 3)"
          },
          {
            "claim": "Q4 — the usual FBE horror story does NOT apply to this device: /data is UNENCRYPTED. Session 6 stripped `fileencryption=aes-256-xts:aes-256-cts:v2` and `keydirectory=/metadata/vold/metadata_encryption` from both vendor fstabs, and every image since derives from work/vendor_a_nofbe.img. There is no wrapped key to become unreadable across a ROM change.",
            "evidence": "/home/altair/Projects/cwowdefu-p12w/docs/log/session-04-05.md:30-34 ; work/fst.txt userdata line has no fileencryption= ; docs/log/session-11.md:94"
          },
          {
            "claim": "Q4 — you must still wipe /data, for different reasons: /data/system/packages.xml records both the signer of every preinstalled app and an SDK level. phh boS is SDK 31 signed with AOSP test-keys; LineageOS 23.x is SDK 36 signed with Lineage keys. Every system package changes signer at once, and 31 -> 36 is a cross-ROM upgrade path AOSP does not support. Keeping /data across that is the single most likely way to produce a non-boot you then misdiagnose as a GSI incompatibility.",
            "evidence": "inference from PackageManagerService signature/SDK reconciliation semantics; corroborated by the community consensus that switching GSI implementations requires wiping both /system and /data (https://droidwin.com/fix-device-not-booting-after-flashing-gsi/)"
          },
          {
            "claim": "Q4 — there is direct device precedent: this tablet has already produced BCB `--reason=init_user0_failed`, and recovery's \"Wipe data / factory reset\" changed the failure mode (recovery formats /data with its own tooling and clears the BCB afterwards). Use recovery's Format data / factory reset, in the SAME session as the flash, so you are not debugging two variables.",
            "evidence": "/home/altair/Projects/cwowdefu-p12w/docs/log/session-11.md:135-158"
          },
          {
            "claim": "Q4 — prefer recovery over `fastboot -w` on THIS device specifically. `fastboot -w` formats GPT partitions by literal name (userdata, cache, metadata), and on this device the partition named `metadata` is a decoy that appears in no fstab — the real /metadata is `md_udc` at 0x7688000. `-w` would format the wrong partition and leave the real one alone. An early session already made exactly this mistake.",
            "evidence": "inference from fastboot's name-based format list, applied to the naming documented in /home/altair/Projects/cwowdefu-p12w/docs/02-device.md (\"/metadata is md_udc. The partition literally named metadata appears in no fstab. An early session erased the wrong one.\")"
          },
          {
            "claim": "Q5 — CONFIRMED: vendor, vendor_boot and boot are all separate from system_a and are untouched by any system flash. vendor_a is a distinct logical partition inside super at sector 6987776 (raw 0x111400000, 631,328,768 B) and liblp never relocates it during a resize. boot_a (0x33200000, 64 MB) and vendor_boot_a are ordinary GPT partitions outside super entirely.",
            "evidence": "lpdump work/super_meta.bin ; docs/02-device.md raw offsets table ; liblp builder.cpp (GetFreeRegions allocates only from unallocated space)"
          },
          {
            "claim": "Q5 — vendor_a is where ALL the load-bearing fixes live and none of them are in system_a: the fstab.mt8788 / fstab.mt6771 SELinux labels (the twelve-session root cause), ORIENTATION_0, and the pending debug.renderengine.backend=gles change. Keep work/vendor_or0.img flashed and do not touch vendor while swapping the GSI — one change per flash.",
            "evidence": "/home/altair/Projects/cwowdefu-p12w/docs/STATUS.md and docs/04-findings.md sections 1, 2, 3"
          },
          {
            "claim": "Q5 — vendor_boot_a (work/vendor_boot_noavb.img) is what makes the whole fastbootd route possible: it carries the first-stage ramdisk plus recovery and fastbootd. If you overwrite it you lose both your flash path and your /data wipe path in one step. Also preserve: system_b (stock system_other, the last stock Android artifact besides vendor), md_udc (real /metadata, VAB snapshot state), para (the BCB — your only reliable failure channel), and the untouchables nvram/nvdata/nvcfg/proinfo/protect*/seccfg/otp.",
            "evidence": "docs/STATUS.md flashed-image table ; docs/02-device.md (\"Never touch\" list, para as BCB) ; docs/log/session-11.md:126-133"
          },
          {
            "claim": "Q5 — do NOT delete system_b to buy space. It sits at sector 6795264 and is what caps contiguous growth at 3,478,126,592 B, but deleting it only raises the ceiling to 3,576,692,736 B (~98 MB more) while destroying the last stock system_other. Not worth it.",
            "evidence": "arithmetic on lpdump extents (system_b is 190920 sectors; the gap between it and vendor_a is 1592 sectors)"
          },
          {
            "claim": "Q6 — rollback is cheap IF you capture metadata first. Before touching anything: `mtk ro 0x3c000000 0x100000 work/super_meta_pre.bin` (the whole liblp metadata region is only 405,504 bytes — 4096 reserved + 2x4096 geometry + 2 x 3 x 65536 slots — so 1 MiB covers it with padding, and it sits entirely at the head of super, nothing at the tail). Verify it against the existing work/super_meta.bin from 2026-08-28 before trusting that one.",
            "evidence": "lpdump header (Metadata max size 65536, slot count 3) + liblp on-disk layout; local ls of work/super_meta.bin"
          },
          {
            "claim": "Q6 — rollback procedure. If flashed via fastbootd: `fastboot flash system work/gsi_nouv.img` restores both content and geometry in one step, because ResizePartition shrinks back to 2,427,691,008 B and ShrinkPartition truncates extents from the end, returning system_a to exactly 4741584 sectors @2048. If flashed via mtkclient: restore the metadata first (`mtk wo 0x3c000000 0x100000 work/super_meta_pre.bin`), then `mtk wo 0x3C100000 0x90B3A000 work/gsi_nouv.img`. work/gsi_nouv.img is the exact currently-running image, 2,427,691,008 B.",
            "evidence": "fastboot.cpp do_flash + liblp ShrinkPartition ; local stat of /home/altair/Projects/cwowdefu-p12w/work/gsi_nouv.img ; docs/STATUS.md"
          },
          {
            "claim": "Q6 — backup/super.bin (6,442,450,944 B, listed as trustworthy) is a STRUCTURAL fallback only, not a working-state fallback. It was read on 2026-08-23, before the SELinux label fix and before ORIENTATION_0, so restoring it gets you a consistent super that will NOT boot to a launcher. If you ever use it you must immediately re-flash work/vendor_or0.img and work/gsi_nouv.img on top.",
            "evidence": "/home/altair/Projects/cwowdefu-p12w/backup/super.bin timestamp 2026-08-23 18:51 ; docs/05-eliminated.md backup-integrity table ; docs/04-findings.md section 1"
          },
          {
            "claim": "Q6 — diagnosis before rollback: on a non-boot, read the BCB with `mtk ro 0x108000 0x80000 work/para_now.bin` then `od -A d -c -N 32` / `strings`. It is not a ring buffer, it survives a hang-then-force-off, and it is where init writes its reason (this is how init_user0_failed was found). That tells you whether to wipe /data or to roll back, and costs one read instead of one flash.",
            "evidence": "/home/altair/Projects/cwowdefu-p12w/docs/log/session-11.md:126-146"
          },
          {
            "claim": "Preconditions specific to the fastbootd route on this device: LK refuses to flash below ~4.0 V (`fastboot getvar battery-voltage`); this is a Virtual A/B device so check `fastboot getvar snapshot-update-status` and issue `fastboot snapshot-update cancel` if it says merging (/ota/snapshots was empty as of session 11, so it should say none); and confirm `fastboot getvar is-logical:system_a` returns yes and `fastboot getvar current-slot` returns a before flashing 'system'.",
            "evidence": "docs/01-access.md rule 5 ; https://source.android.com/docs/core/ota/virtual_ab/implement ; docs/log/session-11.md:94 (/ota/snapshots empty) ; fastboot.cpp is_logical"
          },
          {
            "claim": "MisterZtr/LineageOS_gsi: EROFS variants are UNUSABLE on this tablet for two independent reasons. The repo's own release notes say EROFS \"Requires kernel 5.4+, and the corresponding fstab entries\" — this device is kernel 4.19.191 — and the vendor fstab has exactly one /system line and it says ext4, with no erofs entry to fall back to. Use LineageOS-*-VANILLA-EXT4-GSI.7z or GAPPS-EXT4.",
            "evidence": "https://github.com/MisterZtr/LineageOS_gsi/releases (release body) ; /home/altair/Projects/cwowdefu-p12w/work/fst.txt ; docs/02-device.md (kernel 4.19.191)"
          },
          {
            "claim": "MisterZtr sizes vs this device: VANILLA-EXT4 is ~2.5 GB uncompressed (922 MB as .7z) and GAPPS-EXT4 ~3.2 GB (1.2 GB as .7z). Both exceed the current system_a (2,427,691,008 B), so a resize is mandatory either way. VANILLA-EXT4 fits comfortably under the 3,478,126,592 B contiguous ceiling; GAPPS-EXT4 at 3.2 GB is within it only by ~40 MB if that figure means GiB — measure it with `7z l` before committing, because if it exceeds the ceiling the mtkclient raw route is off the table and fastbootd becomes mandatory.",
            "evidence": "https://sourceforge.net/projects/misterztr-gsi/files/LineageOS/Android%2016/ and the release body on https://github.com/MisterZtr/LineageOS_gsi/releases"
          },
          {
            "claim": "Version-gap caveat on that repo: it publishes ONLY LineageOS 22.x (Android 15) and 23.x (Android 16) — 23 releases total, oldest v2024.12.09, with nothing for LineageOS 19.1/20/21. So the LineageOS option is necessarily a 3-4 version Treble gap over an Android 12 / API 31 vendor. The releases do claim \"support for Android 11 vendors\" and \"For a/b devices only\" (this device is A/B), so it is not ruled out, but it is not the low-risk path.",
            "evidence": "https://api.github.com/repos/MisterZtr/LineageOS_gsi/releases?per_page=100 ; release bodies on https://github.com/MisterZtr/LineageOS_gsi/releases"
          },
          {
            "claim": "Cheapest experiment worth running FIRST, before any resize: phh v416 (AOSP 12.1, 'squeak') ships system-squeak-arm64-ab-vanilla.img.xz at 606,191,932 B compressed — the non-Go counterpart of the boS image already running, same Android version as the vendor, and it has QuickStep. Run `xz -lv` on it; if the uncompressed size is <= 2,427,691,008 B it drops straight into the existing system_a with zero metadata changes, zero resize, and the existing proven `mtk wo 0x3C100000` command. That tests 'does a non-Go GSI fix recents' with the smallest possible blast radius.",
            "evidence": "https://api.github.com/repos/phhusson/treble_experimentations/releases (v416 assets) ; docs/04-findings.md section 4 already identifies phh bvS/bgS for Android 12 as the \"Best technical match\""
          }
        ],
        "confidence": "high",
        "unknowns": [
          "Exact uncompressed byte size of the LineageOS EXT4 images. Only the SourceForge/release-page approximations (\"2.5 GB\", \"3.2 GB\") are available, and whether they mean GB or GiB decides whether GAPPS-EXT4 stays under the 3,478,126,592 B contiguous ceiling. Run `7z l` on the .7z after download before choosing a flash route.",
          "Whether an Android 16 / SDK 36 GSI boots at all on an API-31, kernel-4.19.191 vendor. The repo claims Android 11 vendor support, but nothing here verifies it on MT8183. Untested and not determinable from documentation.",
          "Whether fastbootd is still reachable with the current work/vendor_boot_noavb.img. The last recorded fastbootd use is session 10; sessions 11-13 used mtkclient exclusively, and logs/fastbootd_watch.log is empty. This must be confirmed (`fastboot reboot fastboot` then `fastboot getvar is-userspace`) before the fastbootd plan is viable — if it is not reachable, only the mtkclient route remains and the 3,478,126,592 B contiguous ceiling becomes a hard limit.",
          "Whether a LineageOS 23.x GSI tolerates the FBE-stripped fstab. Android 14+ userspace generally expects FBE; vold may behave differently from the phh A12 image when fileencryption= is absent. This is the most likely place for a new init_user0/vold failure, and the BCB at 0x108000 is where it would show up.",
          "Whether work/super_meta.bin (captured 2026-08-28 21:22) still matches live super metadata. Several flashes happened after it. Re-read 0x3c000000 for 0x100000 and diff before relying on it as the rollback artifact.",
          "Whether `fastboot -w` on this device really formats the decoy GPT `metadata` partition rather than md_udc. This is inference from fastboot's name-based format list applied to the device's nonstandard naming; it has not been tested, and testing it is not worth the risk when recovery's Format data is already proven here.",
          "Whether the LineageOS GSI's own AVB footer or hashtree differs in a way that matters. It should not, given flags=3, but the images were not inspected — only the three local GSIs were (all raw ext4 with an AVBf footer)."
        ]
      }
    ]
  },
  "workflowProgress": [
    {
      "type": "workflow_phase",
      "index": 1,
      "title": "Research"
    },
    {
      "type": "workflow_phase",
      "index": 2,
      "title": "Synthesize"
    },
    {
      "type": "workflow_agent",
      "index": 1,
      "label": "research:repo",
      "phaseIndex": 1,
      "phaseTitle": "Research",
      "agentId": "aaa0a3a295a564acf",
      "model": "claude-opus-5",
      "state": "done",
      "startedAt": 1788050001949,
      "queuedAt": 1788050000433,
      "attempt": 1,
      "lastToolName": "StructuredOutput",
      "lastToolSummary": "MisterZtr/LineageOS_gsi is a patches-and-build-scripts repo…",
      "promptPreview": "TARGET DEVICE FACTS (authoritative, do not contradict):\n- Cwowdefu P12W tablet, MediaTek MT8183, platform string \"mt6771\", board tb8788p1_64_wifi_k419\n- 6 GB RAM, 128 GB UFS storage\n- VENDOR is Android 12 (SP1A.210812.016), VNDK / first_api_level 31, kernel 4.19.191\n- arm64-v8a, A/B slots, Virtual A/B, dynamic partitions inside a \"super\" partition\n- Bootloader UNLOCKED. vbmeta flags=3 (hashtree + …",
      "lastProgressAt": 1788050631167,
      "tokens": 93355,
      "toolCalls": 45,
      "durationMs": 629217,
      "resultPreview": "{\"summary\":\"MisterZtr/LineageOS_gsi is a patches-and-build-scripts repo (no code beyond a `patches/` tree and `apply-patches.sh`), but it publishes prebuilt GSIs — hosted entirely on SourceForge, not GitHub (all 23 GitHub releases have zero attached assets). It only ever offered LineageOS 22.x (Android 15) and 23.x (Android 16); there is no 19.1/20/21 branch or build. A vanilla arm64 A/B build abs…"
    },
    {
      "type": "workflow_agent",
      "index": 2,
      "label": "research:compat",
      "phaseIndex": 1,
      "phaseTitle": "Research",
      "agentId": "aaca9a0a657400644",
      "model": "claude-opus-5",
      "state": "done",
      "startedAt": 1788050002049,
      "queuedAt": 1788050000433,
      "attempt": 1,
      "lastToolName": "StructuredOutput",
      "lastToolSummary": "An Android 12 / VNDK 31 vendor is comfortably inside the su…",
      "promptPreview": "TARGET DEVICE FACTS (authoritative, do not contradict):\n- Cwowdefu P12W tablet, MediaTek MT8183, platform string \"mt6771\", board tb8788p1_64_wifi_k419\n- 6 GB RAM, 128 GB UFS storage\n- VENDOR is Android 12 (SP1A.210812.016), VNDK / first_api_level 31, kernel 4.19.191\n- arm64-v8a, A/B slots, Virtual A/B, dynamic partitions inside a \"super\" partition\n- Bootloader UNLOCKED. vbmeta flags=3 (hashtree + …",
      "lastProgressAt": 1788050642260,
      "tokens": 91400,
      "toolCalls": 56,
      "durationMs": 639021,
      "resultPreview": "{\"summary\":\"An Android 12 / VNDK 31 vendor is comfortably inside the supported Treble window for every current LineageOS GSI: the rule is \\\"GSI Android version >= the version the device shipped with\\\", and MisterZtr's own LineageOS 23.2 (Android 16) release notes state it added support for Android 11 vendors, so a VNDK 31 vendor is one generation newer than their floor. LineageOS 19.1/20/21/22/23 …"
    },
    {
      "type": "workflow_agent",
      "index": 3,
      "label": "research:mtk",
      "phaseIndex": 1,
      "phaseTitle": "Research",
      "agentId": "ad759ec0595589028",
      "model": "claude-opus-5",
      "state": "done",
      "startedAt": 1788050002048,
      "queuedAt": 1788050000434,
      "attempt": 1,
      "lastToolName": "StructuredOutput",
      "lastToolSummary": "There is essentially no public record of anyone running a L…",
      "promptPreview": "TARGET DEVICE FACTS (authoritative, do not contradict):\n- Cwowdefu P12W tablet, MediaTek MT8183, platform string \"mt6771\", board tb8788p1_64_wifi_k419\n- 6 GB RAM, 128 GB UFS storage\n- VENDOR is Android 12 (SP1A.210812.016), VNDK / first_api_level 31, kernel 4.19.191\n- arm64-v8a, A/B slots, Virtual A/B, dynamic partitions inside a \"super\" partition\n- Bootloader UNLOCKED. vbmeta flags=3 (hashtree + …",
      "lastProgressAt": 1788051036159,
      "tokens": 182974,
      "toolCalls": 95,
      "durationMs": 1032921,
      "resultPreview": "{\"summary\":\"There is essentially no public record of anyone running a LineageOS GSI on an MT8183 / tb8788p1 tablet — XDA's mt8183 tag has one unrelated thread, and a July 2026 \\\"Flash LineageOS GSI on Chuwi Hipad Plus\\\" thread has zero replies. The one directly on-point report is a Teclast T40S (MT8183, Android 12, kernel 4.19.191 — the same kernel string as the target): Elixir 13/14 GSIs bootloop…"
    },
    {
      "type": "workflow_agent",
      "index": 4,
      "label": "research:mechanics",
      "phaseIndex": 1,
      "phaseTitle": "Research",
      "agentId": "a95c676ae4e359949",
      "model": "claude-opus-5",
      "state": "done",
      "startedAt": 1788050002132,
      "queuedAt": 1788050000434,
      "attempt": 1,
      "lastToolName": "StructuredOutput",
      "lastToolSummary": "The safe route is fastbootd: `fastboot flash system <img>` …",
      "promptPreview": "TARGET DEVICE FACTS (authoritative, do not contradict):\n- Cwowdefu P12W tablet, MediaTek MT8183, platform string \"mt6771\", board tb8788p1_64_wifi_k419\n- 6 GB RAM, 128 GB UFS storage\n- VENDOR is Android 12 (SP1A.210812.016), VNDK / first_api_level 31, kernel 4.19.191\n- arm64-v8a, A/B slots, Virtual A/B, dynamic partitions inside a \"super\" partition\n- Bootloader UNLOCKED. vbmeta flags=3 (hashtree + …",
      "lastProgressAt": 1788050924977,
      "tokens": 143648,
      "toolCalls": 53,
      "durationMs": 921738,
      "resultPreview": "{\"summary\":\"The safe route is fastbootd: `fastboot flash system <img>` calls liblp's ResizePartition automatically, and liblp only ever appends extents from free space — it never relocates vendor_a — while fastbootd writes through the dm-linear mapper with an -EOVERFLOW guard, so it physically cannot overrun into vendor. super has 3,284,631,552 B free; system_a can grow to 3,478,126,592 B and stil…"
    },
    {
      "type": "workflow_agent",
      "index": 5,
      "label": "synthesize",
      "phaseIndex": 2,
      "phaseTitle": "Synthesize",
      "agentId": "a7ab02731b54596ed",
      "model": "claude-opus-5",
      "state": "done",
      "startedAt": 1788051041294,
      "queuedAt": 1788051038428,
      "attempt": 1,
      "lastToolName": "Bash",
      "lastToolSummary": "for b in android13-release android14-release android15-rele…",
      "promptPreview": "TARGET DEVICE FACTS (authoritative, do not contradict):\n- Cwowdefu P12W tablet, MediaTek MT8183, platform string \"mt6771\", board tb8788p1_64_wifi_k419\n- 6 GB RAM, 128 GB UFS storage\n- VENDOR is Android 12 (SP1A.210812.016), VNDK / first_api_level 31, kernel 4.19.191\n- arm64-v8a, A/B slots, Virtual A/B, dynamic partitions inside a \"super\" partition\n- Bootloader UNLOCKED. vbmeta flags=3 (hashtree + …",
      "lastProgressAt": 1788051681183,
      "tokens": 130158,
      "toolCalls": 28,
      "durationMs": 639888,
      "resultPreview": "# Can you flash LineageOS on the Cwowdefu P12W?\n\n## 1. VERDICT — **Yes, with caveats — but not the build you asked about**\n\nLineageOS is genuinely flashable on this tablet, and there is a variant that drops into your **existing** `system_a` with **no resize, no fastbootd, no metadata edit** — the same `mtk wo 0x3c100000` command you have already run successfully.\n\nBut `MisterZtr/LineageOS_gsi` is …"
    }
  ],
  "totalTokens": 641535,
  "totalToolCalls": 277
}