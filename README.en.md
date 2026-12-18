<p align="center"><img src="docs/icon.png" width="128" alt="Smooth Cloud Library icon"></p>

# Smooth Cloud Library

Browse the films in your cloud drive with Stash, click to play over a direct CDN link, and seek without the mount layer getting in the way.

No downloading films to local disk, no NAS — everything installs on one Windows PC. The setup guide is written for your AI agent to execute; you only make decisions, scan QR codes to log in, and verify the result.

**[Full setup guide (Chinese)](私人影库方案-115完整版v0.3.1.md)** · **[Templates](templates-v0.3.1/)** · **[Acceptance checklist](templates-v0.3.1/验收清单.md)**

Windows 10/11 64-bit · 115 cloud drive (membership) · only 115 has been tested so far; other cloud drives are unverified and not promised

[简体中文](README.md) · **English**

> The full deployment guide is in Chinese, and the Chinese version is authoritative. This page is a summary; hand the Chinese guide to your AI agent — modern agents read Chinese fine.

## Screenshots

![Demo: click Direct Play on the scene page, PotPlayer opens and seeking recovers instantly](docs/demo.gif)

![Library list](docs/screenshots/library-list.png)

![Direct-play button on the scene page](docs/screenshots/scene-direct-play.png)

Screenshots use blind-test sample data (mainstream films), not a real private library.

## How it works

Four free tools on one Windows PC, talking only over localhost (127.0.0.1):

| Component | Role |
|---|---|
| CloudDrive2 | Mounts 115 as a local drive letter so Stash can scan it; responsible for visibility, not playback |
| Stash | Scans the mounted drive and builds the library for browsing and search; uses oshash fingerprints (head/tail reads only) |
| OpenList | Exchanges a 115 file for a CDN direct link locally, bound to localhost, using a read-only account |
| handler template + custom.js | The scene-page button wakes a local protocol handler: path translation, link exchange with a fixed User-Agent, link caching, automatic fallback, PotPlayer launch. Templates are ready-made; the AI only installs and fills in parameters |
| PotPlayer | Plays straight from the CDN, launched with the same User-Agent used to obtain the link |

Why mounted playback stutters when seeking: every seek through a mount layer is a slow random read against the cloud drive. Direct playback bypasses the mount — PotPlayer streams from the 115 CDN, where seeking is ordinary random access.

One pitfall the guide works around: **115 direct links are signed for the User-Agent used to obtain them.** Play with a different UA and the CDN returns 403. The handler exchanges the link with a fixed UA and launches PotPlayer with the same UA via its `/user_agent` parameter, so the two always match.

Also included: direct-link caching (repeat clicks don't re-hit the API), automatic fallback to the mounted path if link exchange fails, a read-only OpenList account for link exchange (never admin), autostart after reboot, and a written-down rate-limit discipline for the 115 API (one call per 2 seconds, one full scan, targeted rescans, stop and cool down at the first sign of throttling).

Not included — and how you'd do each anyway:

- **Metadata matching/organizing** (fingerprints, performers, tags, covers, dedup): use Stash's built-in stash-box identification against StashDB / ThePornDB etc. (account required, some invite-only), matching by fingerprint or filename/code. This guide leaves titles as raw filenames; identification steps are not included or blind-tested — see the Stash docs.
- **Cloud drives other than 115**: see "Other drives / other players" below. The skeleton transfers; per-drive signing/rate-limit behavior does not. Unverified, not promised.
- **In-browser direct-link playback**: patch custom.js so the scene-page player source is swapped for the CDN direct link, bypassing local transcoding. Limits: browsers only play mp4/H.264-class formats, and whether the 115 CDN allows cross-origin playback is untested. Not implemented.
- **Playback-progress write-back**: the player would report progress on pause/exit and the handler would write it back via the Stash GraphQL API. Feasible, not implemented.
- **Playback away from this PC**: use Tailscale. Put the home PC and your travel device on the same tailnet (100.x addresses), expose Stash/OpenList on the Tailscale address instead of only 127.0.0.1, install the same handler on the travel device with the OpenList address set to the home PC's Tailscale IP, and add that origin to the browser's no-prompt protocol policy. The home PC must stay on. The author's own three-machine setup works exactly this way (tested); the single-PC guide doesn't include these steps.
- **Local files**: just install Stash and scan the local disk. No OpenList, CloudDrive2 or handler needed.

## Getting started

**Free and open source.** The full guide and templates are in this repository. Download the zip from [Releases](https://github.com/fwt963/smooth-cloud-library/releases) (or clone the repository) and hand the guide to an AI agent that can operate your PC:

1. The AI inventories your environment (Windows version, drive letters, ports, installed tools), then deploys OpenList, CloudDrive2 and Stash in the guide's order, and configures direct playback and autostart;
2. You only step in to scan QR codes (two scan points), log in, click UAC confirmations, make decisions, and finally click play and drag the seek bar once yourself. Filling parameters, creating storage and accounts — the AI does that via APIs; it will not ask you to fill in complex form fields;
3. Every step has a verification standard and a failure fallback; the AI must not claim "done" for anything it hasn't verified.

Prerequisites: Windows 10/11 64-bit, a 115 membership account, a free drive letter for the mount, and enough local space for the Stash library (20 GB+ for tens of thousands of films). The first full scan can take hours at large scale.

## Privacy and boundaries

- **Secrets stay on your machine.** 115 login state, the read-only account password and login tokens live only in local files with tightened permissions — never in chat logs or sent to third-party sites. The handler never uses OpenList admin rights; the copyable "permanent token" in OpenList settings equals full admin and is explicitly banned by the guide.
- **The 115 driver is a reverse-engineered interface.** OpenList states its team will not actively maintain it; if 115 changes its API, it may break until the driver updates. No promise of permanent availability.
- **No promise of never being throttled.** The rate-limit discipline lowers the odds; it is not a guarantee. Don't hammer the same account from multiple devices and tools at once.
- **Read-only.** Scanning and playback never delete or modify your film files.
- **Single-PC boundary.** This PC must be on and logged in while you watch; away-from-home playback via Tailscale is described above but not included in the single-PC guide steps.
- **Measured results.** Two blind tests on 2026-12-16 (single Windows 11 VM, 4 cores, 4–8 GB dynamic memory, virtual GPU without hardware decoding, 14 large sample films): round one passed acceptance 16/16, full chain auto-recovered ~75 seconds after reboot; round two was built from scratch by a desktop AI that had no part in developing the guide, using only the guide + templates, in 1 h 31 min wall clock including human wait time, acceptance 15/16 — the single failure was the executor leaking the read-only token into one line of chat output, immediately rotated and voided, with no leak in delivered files; the guide's secret-handling rules were tightened accordingly. Seeking conclusions hold; high-bitrate decoding smoothness and scan speed do not extrapolate to real hardware or tens of thousands of films.

## Versions

| Component | Adapted version | Source |
|---|---|---|
| Guide + templates | v0.3.1 | This repository |
| Stash | v0.32.1 | Official stashapp GitHub |
| OpenList | v4.2.10 (stable) | Official OpenListTeam channels |
| CloudDrive2 | Windows core service, 1.2.4 in blind tests (free tier: 2 cloud drives, 1 mount) | Official site |
| PotPlayer | Current 64-bit build | potplayer.tv |

Install only from official sources — OpenList holds your cloud-drive authorization; an untrusted source means handing over your account.

## Other cloud drives / other players

The skeleton is not hard-wired to 115 and PotPlayer. In principle, swapping in another cloud drive or another player and letting your AI adapt the setup should work:

- **The skeleton transfers.** The scan chain mounts the drive as a drive letter for Stash to scan; the playback chain exchanges a direct link via local OpenList and feeds it to the player. The handler does only three things: receive the play link from the scene page, exchange it for a direct link, and launch the player with the same User-Agent used for the exchange. A different combination mostly means re-wiring those three joints, not starting over.
- **Swapping the cloud drive means changing:** the OpenList driver and its login method; the mount method, depending on whether CloudDrive2 supports that drive (its support list is limited — drives not on it, such as Quark, need a detour like mounting via OpenList WebDAV, untested); and the rate-limit pacing, which must be re-derived for that drive's anti-abuse rules rather than copying 115's one-call-per-2-seconds.
- **Swapping the player means changing:** launch arguments and how the UA is set. mpv has a `--user-agent=<string>` option; VLC has `--http-user-agent` (verify it actually takes effect in your version). For any other player, first check its own docs for a way to set the UA — without one, UA-signed direct links won't play.

**Note: only 115 + PotPlayer has actually been tested (two blind tests). Other combinations are unverified and not promised.** Whether a drive's direct links are UA-signed, how strict its rate limits are, and whether the scan chain works at all cannot be carried over from 115, and a tool's support list is not proof of a working setup.

If you try another combination, please open an issue or PR with your results — which drive, which player, what you changed, where you got stuck. One verified combination at a time; the compatibility table gets built together.

## Support

This is a personal project maintained in spare time; no response-time commitment. When opening an issue, please attach your executing AI's log and the step where it got stuck. If you hit account rate limits, stop and let it cool down first — do not retry repeatedly.

## License

The guide and templates are open-sourced under the [MIT License](LICENSE). Stash, OpenList, CloudDrive2 and PotPlayer each remain under their own licenses and terms.

**If this helps you organize your cloud films and seek without stutter, a ⭐ is appreciated.**
