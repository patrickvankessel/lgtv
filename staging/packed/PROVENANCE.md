# PROVENANCE — staged SlopBro single-file builds

Both files are `v0.1.0` single-file builds (upstream release 2026-09-28,
"add workaround for LG's patch attempt"). SHA256 in `../ipk/SHA256SUMS`.

| File | What | sha256 |
|---|---|---|
| `slopbro_packed_v0.1.0.py` | Upstream release asset, unmodified | `b0a7cb12…1ad8` |
| `slopbro_packed_v0.1.0-lgtv-patch.py` | Built from our clone (`tools/slopbro` @ `21023d5` + tunnel patch) | `de14f5bf…f503` |

- Upstream asset: https://github.com/throwaway96/slopbro/releases/download/v0.1.0/slopbro_packed.py
- Verification performed 2026-10-27: regenerating from the clone's pristine
  `v0.1.0` tag source with `tools/package_single_file.py` (Python 3.12) was
  **byte-identical** to the release asset.
- The `-lgtv-patch` build embeds the 8-line `SLOPBRO_PAGE_URL` env override
  (see `../../docs/slopbro-tunnel.patch`) so the fallback works through the
  cloudflared tunnel on this NAT'd VM.
- Runtime: runs on `python3` 3.10 (tested; `--test-server simple` smoke passed
  and request tracking works). The *packaging tool* needs Python 3.12, not the
  launcher.

Rebuild the patched variant:

```bash
cd /root/lgtv/tools/slopbro
python3.12 tools/package_single_file.py --out /tmp/slopbro_packed_v0.1.0-lgtv-patch.py
sha256sum /tmp/slopbro_packed_v0.1.0-lgtv-patch.py   # expect de14f5bf…
```
