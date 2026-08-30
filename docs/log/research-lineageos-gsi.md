# Research: which LineageOS GSI to flash (session 14, pre-flash)

**Validity: the recommendation was correct and was acted on. Two of its four supporting arguments
were later disproven.** This file replaces a 659-line raw JSON dump of the research run; the
conclusions and the reasoning that mattered are kept, the transcript is not.

## The question

Could a LineageOS GSI replace the phh Android 12 **Go** image, whose only real defect was a dead
recents button? Two candidate sources were compared: `MisterZtr/LineageOS_gsi` (which the user had
found) and AndyYan's `lineage-20-td` builds.

## The recommendation — correct, and it is what runs today

```
https://sourceforge.net/projects/andyyan-gsi/files/lineage-20-td/lineage-20.0-20251021-UNOFFICIAL-arm64_bvS.img.gz
997,826,819 B compressed  ->  2,244,476,928 B raw
```

Chosen because it fits `system_a` (2,427,691,008 B) with **no resize, no fastbootd and no metadata
edit** — the same `mtk wo 0x3c100000` write already proven to work; because `-td` carries the full
TrebleDroid patchset rather than the "light" variant; and because `bvS` is A/B + vanilla + phh
SuperUser, so it ships Trebuchet **with** QuickStep, which is the whole point.

## Why `MisterZtr/LineageOS_gsi` was rejected

Two reasons still stand:

- **It needs a resize.** 2.73 GB against a 2.43 GB partition, so it requires fastbootd — unverified
  on this device since session 10 — or a metadata rewrite. That stacks a second unknown on top of an
  already-risky version jump.
- **It only builds Android 15/16.** No LineageOS 20 or 21 exists there, so it could not offer a
  conservative fallback even if one was wanted.

Two reasons have since been disproven and should not be reused:

- ~~"Its VNDK snapshot is 30, not 31, so vendor HALs cannot link."~~ The patch reading was accurate
  (`PRODUCT_EXTRA_VNDK_VERSIONS += 30` is a replacement, not an addition) but the **conclusion was
  wrong**: Android 14 subsequently booted here with no VNDK APEX at all and served 54 HALs.
  See [../04-findings.md](../04-findings.md) §5.
- ~~"Android 15 deletes the GLES RenderEngine, removing the only fix for the SurfaceFlinger capture
  crash."~~ The deletion is real — `frameworks/native/libs/renderengine/gl/` is 404 on
  android15-release — but it is **moot**, because the capture crash turned out to be specific to the
  phh Android 12 build and does not occur on LineageOS 20 under the default `skiagl`.
  See [../04-findings.md](../04-findings.md) §6.

## The lesson

The research produced the right answer for partly wrong reasons. Every VNDK argument here — mine and
the four subagent reports' — reasoned from build configs and documentation rather than from booting
an image. The one measurement that settled it took a single flash. **Prefer the cheap experiment
over the deep paper trail when the experiment is reversible**, and `system_a` always was: `vendor` is
untouched by a system write, and the previous image stays on disk as a rollback.

The version ceiling is real, but it is the TEE Root of Trust ([../04-findings.md](../04-findings.md)
§4), which none of the research anticipated.
