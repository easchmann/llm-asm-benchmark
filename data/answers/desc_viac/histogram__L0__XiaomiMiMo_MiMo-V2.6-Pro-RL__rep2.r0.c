/*
 * histogram()
 *
 *   for (b = 0; b < nbins; b++) hist[b] = 0;
 *   for (i = 0; i < n;      i++) hist[data[i]]++;
 *
 * A plain C11 implementation, tuned for x86-64/gcc.
 *
 * Why not just the two loops above?
 * A scatter update "hist[v]++" is a load/add/store pair on the same
 * address.  If the data is clustered (sorted input, point masses, few
 * distinct values) the same counter is touched again and again and the
 * CPU has to serialise those updates through store-to-load forwarding,
 * which costs ~5-6 cycles per element (vs. ~1 cycle for unrelated
 * counters).
 *
 * The tiled path removes that serialisation: element i is accumulated
 * into sub-histogram (i mod NTILE), so two consecutive elements can never
 * address the same counter and every counter is touched at most once per
 * NTILE elements.  The sub-histograms are summed into hist at the end.
 * The scratch space is bounded (16 KiB) and kept inside L1/L2, so the
 * extra memory traffic is negligible compared with the traversal of data.
 *
 * For very large nbins the sub-histograms would not fit in cache any
 * more; there we count directly, but coalescing equal runs first so that
 * long runs (sorted / constant data) only produce one RMW per run.
 */

/* Unroll factor of the scatter loop (also the number of free "slots"). */
#define HB_UNROLL     8
/* Maximum number of scratch cells used by the tiled path (16 KiB). */
#define HB_MAX_CELLS  2048L

/*
 * Tiled counting loop.  Layout of `sub` is
 *
 *      sub[bin * NTILE + slot]
 *
 * where NTILE = 1 << LOG.  The unrolled iteration k contributes to slot
 * (k & (NTILE-1)), which gives a constant displacement and lets gcc use a
 * single SIB instruction like  addq $1, K(%base, %idx, 2/4/8).
 */
#define HB_TILE(LOG, MASK)                                                 \
    do {                                                                   \
        const long *restrict q = dp;                                       \
        long left = n;                                                     \
                                                                           \
        while (left >= HB_UNROLL) {                                        \
            const long v0 = q[0], v1 = q[1], v2 = q[2], v3 = q[3];         \
            const long v4 = q[4], v5 = q[5], v6 = q[6], v7 = q[7];         \
                                                                           \
            sub[((0 & (MASK)) + (v0 << (LOG)))] += 1;                      \
            sub[((1 & (MASK)) + (v1 << (LOG)))] += 1;                      \
            sub[((2 & (MASK)) + (v2 << (LOG)))] += 1;                      \
            sub[((3 & (MASK)) + (v3 << (LOG)))] += 1;                      \
            sub[((4 & (MASK)) + (v4 << (LOG)))] += 1;                      \
            sub[((5 & (MASK)) + (v5 << (LOG)))] += 1;                      \
            sub[((6 & (MASK)) + (v6 << (LOG)))] += 1;                      \
            sub[((7 & (MASK)) + (v7 << (LOG)))] += 1;                      \
                                                                           \
            q += HB_UNROLL;                                                \
            left -= HB_UNROLL;                                             \
        }                                                                  \
        while (left > 0) {                                                 \
            sub[(*q << (LOG))] += 1;      /* tail goes to slot 0 */        \
            ++q;                                                           \
            --left;                                                        \
        }                                                                  \
    } while (0)


void histogram(long n, const long *data, long nbins, long *hist)
{
    /* Local restricted copies; data and hist are known not to overlap. */
    long *restrict hp = hist;
    const long *restrict dp = data;

    if (nbins <= 1024) {
        long sub[HB_MAX_CELLS] = { 0 };   /* uninitialised really, zeroed below */
        long nbuf;
        long cells;
        long k;
        long b;

        /*
         * Pick the largest power-of-two number of sub-histograms that
         * still keeps the whole scratch array inside 16 KiB, so that the
         * dependency breaking is free in terms of cache pressure.
         */
        if (nbins <= 256)      nbuf = 8;   /* 8 * 256  = 2048 cells */
        else if (nbins <= 512) nbuf = 4;   /* 4 * 512  = 2048 cells */
        else                   nbuf = 2;   /* 2 * 1024 = 2048 cells */

        cells = nbins * nbuf;
        for (k = 0; k < cells; ++k)
            sub[k] = 0;

        if (nbuf == 8)      { HB_TILE(3, 7); }
        else if (nbuf == 4) { HB_TILE(2, 3); }
        else                { HB_TILE(1, 1); }

        /* Fold the sub-histograms into the result. */
        {
            const long *sp = sub;
            for (b = 0; b < nbins; ++b) {
                long tot = 0;
                long t;
                for (t = 0; t < nbuf; ++t)
                    tot += sp[t];
                hp[b] = tot;
                sp += nbuf;
            }
        }
        return;
    }

    /* ---- large nbins: count directly, coalescing runs of equal values ---- */
    {
        long b;

        for (b = 0; b < nbins; ++b)
            hp[b] = 0;

        if (n > 0) {
            const long *q = dp;
            const long *e = dp + n;
            long cur = q[0];
            long cnt = 1;

            for (++q; q != e; ++q) {
                long v = *q;
                if (v == cur) {
                    ++cnt;
                } else {
                    hp[cur] += cnt;
                    cur = v;
                    cnt = 1;
                }
            }
            hp[cur] += cnt;
        }
    }
}
