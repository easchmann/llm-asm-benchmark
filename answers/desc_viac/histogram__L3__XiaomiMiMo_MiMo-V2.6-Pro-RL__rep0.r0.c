/* histogram.c
 *
 *   void histogram(long n, const long *data, long nbins, long *hist)
 *
 * Counts how many times each value 0..nbins-1 occurs in data[], storing
 * the count of bin b in hist[b].
 *
 * Plain C11 (no standard-library includes), gcc / x86-64.  The only
 * compiler facilities used are __builtin_memset and __builtin_prefetch,
 * which do not require any header.
 */

void histogram(long n, const long *data, long nbins, long *hist)
{
    /* The spec guarantees that data[] and hist[] do not overlap, so
     * restrict is legal and lets gcc schedule the inner loops well. */
    const long *restrict d = data;
    long *restrict h = hist;
    long i, j;

    /* ----------------------------------------------------------
     * 1. Clear the output array (its previous contents are unknown).
     *
     * For large bin counts use the streaming-store behaviour of
     * __builtin_memset (full store bandwidth, no RFO traffic); for
     * small ones a plain loop, which gcc expands inline, has less
     * overhead than a library call.
     * ---------------------------------------------------------- */
    if ((unsigned long)nbins <= 4096UL) {
        for (j = 0; j < nbins; ++j) {
            h[j] = 0;
        }
    } else {
        __builtin_memset(h, 0, (unsigned long)nbins * sizeof(long));
    }

    /* ----------------------------------------------------------
     * 2. Accumulate.
     *
     * If the histogram itself fits into L1/L2 the scatter-inc loop is
     * already optimal: one cheap load-modify-store per element, no
     * work to batch or to prefetch away.
     * ---------------------------------------------------------- */
    if (nbins <= 16384) {
        for (i = 0; i < n; ++i) {
            ++h[d[i]];
        }
        return;
    }

    /* For a big histogram most accesses to h[] miss the caches.  Bring
     * the line of a future bin into the cache a few dozen elements
     * ahead so that the latency is hidden instead of stalling the
     * loop.  The lookahead is kept inside the reorder-buffer window
     * so the prefetches really do run early. */
    {
        const long look = 32;
        const long lim  = n - look;     /* may be negative: loop does 0 iterations */

        for (i = 0; i <= lim; ++i) {
            __builtin_prefetch(&h[d[i + look]], 1, 3);   /* write intent */
            ++h[d[i]];
        }
        for (; i < n; ++i) {
            ++h[d[i]];
        }
    }
}
