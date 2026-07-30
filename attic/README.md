# Superseded

Earlier iterations, kept for the reasoning only. None of these are the patch.

- `quirks-table.h.snippet`, `quirks.c.snippet` — "Option A": hand-written
  `QUIRK_AUDIO_FIXED_ENDPOINT` audioformats pinning both directions to one
  rate. Worked, but discarded the descriptor-derived `chmap` and `fmt_bits`
  (PipeWire showed the source as `mono-fallback`), permanently gave up 96 kHz,
  and still hit `cannot set freq 48000 to ep 0x82` in 5 of 20 full-duplex
  cycles because UAC1 re-issues the rate request at every EP configuration.
- `quirks-table.h.dualrate.snippet`, `optional-uac1-shared-clock.patch` —
  first draft of the shared-clock idea, still built on fixed endpoints.
- `apply-quirk.py` — applier for the above.

Two dead ends worth not repeating:

- `QUIRK_FLAG_FIXED_RATE` gates `init_sample_rate()` behind
  `if (!ep->fixed_rate)`. On UAC1 that suppresses the per-endpoint rate
  programming the device requires, leaving only the probe-time `SET_CUR` that
  `create_fixed_stream_quirk()` sends right after `usb_set_interface(iface, 0)`
  — where the AS interfaces have `bNumEndpoints 0`, so it never reaches an
  endpoint. Result: silence in both directions.
- `.attributes = 0` makes `set_sample_rate_v1()` bail before sending anything,
  which is the same failure by another route.

The shipped patch avoids all of this by not overriding the parser at all.

- `dkms-install.sh`, `dkms-reload.sh` — the original two-step install, before
  there was a top-level `install.sh`. They only handled the kernel module and
  ignored the two userspace configs, which are what actually fix the
  microphone and the stuttering. Superseded; kept only for reference.
