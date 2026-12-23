# histogram at the small size

A call of `histogram` at the small size takes about 7 us, and its times vary between processes: in the drift sample of
the repeat session (`../repeat/`), the same binary (ecedad78, Claude Opus 5.5 rep2, small) took 5.65 us in both repeat
passes and in the main run, but 20.1 us in the drift pass of the same session. A single recheck pair of the main
timings for histogram small differed by 16%.

`retime/` re-times all passing histogram programs at both sizes in a separate session, to measure this spread.
