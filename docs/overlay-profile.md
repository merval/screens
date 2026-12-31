# Animated output profile (#11)

Run `CUESCREENS_PROFILE_OVERLAY=1 zsh Tools/dev/run_selftests.sh` with Xcode selected.
The runner creates a temporary library. The profiler requires all display outputs
off and attaches no sinks. Read BUGFIX.json.profile in the printed report directory.
The profile replaces the normal checks for that run. Run the script again without
the variable to check sharing, animation, scale separation, stopping and clearing.

The fixture shows two lines of text on one audience screen, first static and then
with continuous wave motion. After a 300 ms warm-up, each case samples two seconds.
Main % is summed wall time in OverlayRenderer.render divided by elapsed time.
A background task waits 10 ms between probes and measures dispatch to the main
actor. A blocked probe delays the next sample, so these percentiles can undercount
stalls. They measure queue delay, not end-to-end mouse latency.

## Local debug measurements

One run per version on the same Mac. Matching outputs share the same screen.
Static text had zero overlay redraws after warm-up in all cases.

| Moving text | Outputs | Main % before → shared | Queue p95 ms before → shared |
|---|---:|---:|---:|
| 720p | 1 | 30 → 30 | 8.5 → 9.1 |
| 720p | 2 | 49 → 31 | 4.1 → 2.8 |
| 720p | 3 | 70 → 28 | 8.1 → 2.5 |
| 1080p | 1 | 34 → 32 | 11.4 → 10.6 |
| 1080p | 2 | 62 → 33 | 11.5 → 11.3 |
| 1080p | 3 | 85 → 34 | 9.8 → 11.9 |

Three 1080p outputs received 181 overlay updates before and 180 after in
roughly two seconds. Sharing reduced duplicate work but queue latency varied.
The profile excludes physical outputs, transport, and click delivery. Different
screens still need independent draws. These figures are observations, not CI limits.
