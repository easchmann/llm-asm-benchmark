/* ---------------------------------------------------------------------
 *  void histogram(long n, const long *data, long nbins, long *hist)
 *
 *  C11, gcc, x86-64 Linux.  No libc includes required.
 *
 *  Implementation notes
 *  --------------------
 *  * The output is always zeroed first (hist is undefined on entry).
 *  * data values are assumed to lie in [0, nbins-1].
 *  * Small/medium histograms are counted with a heavily unrolled loop;
 *    the whole table stays cached and the loop is limited only by the
 *    load/store throughput of the core.
 *  * Large histograms cannot be kept resident in the caches, so the
 *    (essentially random) table lookups are prefetched a long way in
 *    advance to create memory-level parallelism.
 *  * nbins == 1 and nbins == 2 are answered directly, which removes the
 *    read-modify-write dependency chain for those degenerate cases.
 * -------------------------------------------------------------------*/

void histogram(long n, const long *data, long nbins, long *hist)
{
    const long * restrict d = data;
    long *       restrict h = hist;

    long b, i;

    /* ------------------------------------------------------------------
     * 1.  Zero the output table.
     *
     * Storing four entries per iteration gives gcc a trivially
     * vectorisable pattern while keeping the loop overhead negligible
     * for very small nbins, too.
     * ----------------------------------------------------------------*/
    for (b = 0; b + 3 < nbins; b += 4) {
        h[b]     = 0;
        h[b + 1] = 0;
        h[b + 2] = 0;
        h[b + 3] = 0;
    }
    for (; b < nbins; ++b)
        h[b] = 0;

    /* ------------------------------------------------------------------
     * 2.  Degenerate bin counts.
     * ----------------------------------------------------------------*/
    if (nbins == 1) {
        h[0] = n;
        return;
    }

    if (nbins == 2) {
        /* Every data item is 0 or 1, so counting the ones is enough. */
        long cnt1 = 0;
        const long lim = n - (long)((unsigned long)n & 7UL);

        for (i = 0; i < lim; i += 8)
            cnt1 += (d[i + 0] == 1) + (d[i + 1] == 1) + (d[i + 2] == 1) +
                    (d[i + 3] == 1) + (d[i + 4] == 1) + (d[i + 5] == 1) +
                    (d[i + 6] == 1) + (d[i + 7] == 1);
        for (; i < n; ++i)
            cnt1 += (d[i] == 1);

        h[0] = n - cnt1;
        h[1] = cnt1;
        return;
    }

    /* ------------------------------------------------------------------
     * 3.  Main counting.
     * ----------------------------------------------------------------*/
    if ((unsigned long)nbins <= 32768UL) {
        /* <= 256 KiB table: stays in L1/L2, just run flat out. */
        const long lim = n - (long)((unsigned long)n & 7UL);

        for (i = 0; i < lim; i += 8) {
            h[d[i + 0]]++;
            h[d[i + 1]]++;
            h[d[i + 2]]++;
            h[d[i + 3]]++;
            h[d[i + 4]]++;
            h[d[i + 5]]++;
            h[d[i + 6]]++;
            h[d[i + 7]]++;
        }
        for (; i < n; ++i)
            h[d[i]]++;
    } else {
        /* The table does not fit in the caches any more: look ahead so
         * that the random accesses overlap instead of stalling. */
        const long dist = ((unsigned long)nbins <= 1048576UL) ? 64L : 256L;
        const long lim  = n - dist;

        for (i = 0; i < lim; ++i) {
            __builtin_prefetch(&h[d[i + dist]], 1, 2);
            h[d[i]]++;
        }
        for (; i < n; ++i)
            h[d[i]]++;
    }
}
