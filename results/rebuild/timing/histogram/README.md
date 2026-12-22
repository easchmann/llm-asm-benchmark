# Re-timed histogram answers

Update 2026-12-15: all passing histogram answers were re-timed at both sizes, see `retime/`. The large size
reproduces; the small size is bimodal between processes (70 of 441 programs change by more than 1.5x), so the paper's
small-size values lie within the spread between sessions.

What was found before the re-time:

1. `perkernel_check.md` (scripts/perkernel_check.py) recomputes the per-kernel table of the paper (tab:perkernel, 240 cells) from the main
   timings. 217 cells agree to rounding. 19 differ by 0.02-0.06 (<=0.4%; 2mm, 3mm, bicg, gesummv, syrk, trmv; not explained). The only
   cells that differ clearly are **histogram at the small size**: Claude Opus 5 1.18 (paper 1.28), Opus 5.5 1.22 (1.30), Kimi-K3 0.99 (1.06),
   Sonnet 5.5 0.82 (0.84). Histogram at the large size and gcc -O3/-O2 (1.00/1.01) agree. So the paper's histogram small values
   are 2-9% higher than the main timings give, by a different amount per model (not a shift of the reference).
2. scripts/paper_plots.py (repo) reads a report named "unlimited rerun + histogram retime" from the lost folder; nothing in the
   repo, the main timings or the paper copy says which histogram programs were re-timed or why.
3. Main timings: 568 passing histogram programs, all ok at both sizes in the main data. In the main sessions all 24 textbook kernels
   changed harness id after the first session, not histogram only. A single main-timing recheck pair of histogram small differed by 16%.
4. New evidence: in the drift sample, the same histogram binary (ecedad78, Opus 5.5 rep2, small) took 5.65 us in both repeat
   passes and in the main run (5.65 us) but 20.1 us in the drift pass of the same session. Histogram small (about 7 us per call)
   can therefore be bimodal between processes. That would make a separate re-timing plausible, but it does not say which
   programs the paper re-timed.

The programs and the reason of the paper's re-time are still not identified; `retime/` times all of them instead.
