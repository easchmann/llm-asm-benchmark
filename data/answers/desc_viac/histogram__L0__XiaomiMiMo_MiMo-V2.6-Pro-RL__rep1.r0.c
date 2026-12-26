/*
 *  histogram
 *
 *  hist[0 .. nbins-1] is overwritten with the histogram of the n values
 *  data[0 .. n-1]; every data[i] is known to lie in [0, nbins).
 *
 *  Plain C, no external dependencies (the prefetch helper is a GCC builtin).
 */

#if defined(__GNUC__) || defined(__clang__)
#define PREFETCH_W(p) __builtin_prefetch((p), 1, 3)   /* write intent */
#else
#define PREFETCH_W(p) ((void)0)
#endif

void histogram(long n, const long *data, long nbins, long *hist)
{
    long b, i;

    /* ------------------------------------------------------------------
     *  Fast path: few bins and a long input.
     *
     *  The counters are kept in 8 disjoint replicas that live side by side
     *  in the L1 cache and are merged at the end.  Two neighbouring input
     *  values that hit the same bin then touch different addresses, which
     *  splits one long serial read-modify-write chain into 8 short chains
     *  that the machine can run in parallel.  This helps a lot for skewed
     *  data and costs almost nothing for uniform data.
     * ------------------------------------------------------------------ */
    if (nbins <= 256 && n >= 256 * nbins) {
        long buf[2048];              /* 8 replicas x up to 256 bins = 16 KiB */

        long *c0 = buf + 0 * nbins;
        long *c1 = buf + 1 * nbins;
        long *c2 = buf + 2 * nbins;
        long *c3 = buf + 3 * nbins;
        long *c4 = buf + 4 * nbins;
        long *c5 = buf + 5 * nbins;
        long *c6 = buf + 6 * nbins;
        long *c7 = buf + 7 * nbins;

        for (b = 0; b < 8 * nbins; b++)
            buf[b] = 0;

        for (i = 0; i <= n - 8; i += 8) {
            c0[data[i + 0]]++;
            c1[data[i + 1]]++;
            c2[data[i + 2]]++;
            c3[data[i + 3]]++;
            c4[data[i + 4]]++;
            c5[data[i + 5]]++;
            c6[data[i + 6]]++;
            c7[data[i + 7]]++;
        }

        /* remaining elements: continue the cycle of replica numbers */
        for (; i < n; i++)
            buf[(i & 7) * nbins + data[i]]++;

        for (b = 0; b < nbins; b++)
            hist[b] = c0[b] + c1[b] + c2[b] + c3[b] + c4[b] + c5[b] + c6[b] + c7[b];

        return;
    }

    /* ------------------------------------------------------------------
     *  General case.
     * ------------------------------------------------------------------ */

    /* clearing is vectorised by the compiler */
    for (b = 0; b < nbins; b++)
        hist[b] = 0;

    i = 0;

    if (nbins >= 4096) {
        /*
         * The counter array no longer fits in the L1 cache.  Ask the
         * hardware to fetch the histogram cells of an input block that is
         * 32 elements ahead, so that the misses overlap with the work for
         * the two blocks in between.  All 16 updates of the block are
         * issued together as well, giving plenty of independent accesses
         * in flight.
         */
        for (; i <= n - 48; i += 16) {
            PREFETCH_W(hist + data[i + 32]);
            PREFETCH_W(hist + data[i + 33]);
            PREFETCH_W(hist + data[i + 34]);
            PREFETCH_W(hist + data[i + 35]);
            PREFETCH_W(hist + data[i + 36]);
            PREFETCH_W(hist + data[i + 37]);
            PREFETCH_W(hist + data[i + 38]);
            PREFETCH_W(hist + data[i + 39]);
            PREFETCH_W(hist + data[i + 40]);
            PREFETCH_W(hist + data[i + 41]);
            PREFETCH_W(hist + data[i + 42]);
            PREFETCH_W(hist + data[i + 43]);
            PREFETCH_W(hist + data[i + 44]);
            PREFETCH_W(hist + data[i + 45]);
            PREFETCH_W(hist + data[i + 46]);
            PREFETCH_W(hist + data[i + 47]);

            hist[data[i +  0]]++;
            hist[data[i +  1]]++;
            hist[data[i +  2]]++;
            hist[data[i +  3]]++;
            hist[data[i +  4]]++;
            hist[data[i +  5]]++;
            hist[data[i +  6]]++;
            hist[data[i +  7]]++;
            hist[data[i +  8]]++;
            hist[data[i +  9]]++;
            hist[data[i + 10]]++;
            hist[data[i + 11]]++;
            hist[data[i + 12]]++;
            hist[data[i + 13]]++;
            hist[data[i + 14]]++;
            hist[data[i + 15]]++;
        }
    }

    /* unrolled head/main part without prefetching (counters are L1 sized) */
    for (; i <= n - 16; i += 16) {
        hist[data[i +  0]]++;
        hist[data[i +  1]]++;
        hist[data[i +  2]]++;
        hist[data[i +  3]]++;
        hist[data[i +  4]]++;
        hist[data[i +  5]]++;
        hist[data[i +  6]]++;
        hist[data[i +  7]]++;
        hist[data[i +  8]]++;
        hist[data[i +  9]]++;
        hist[data[i + 10]]++;
        hist[data[i + 11]]++;
        hist[data[i + 12]]++;
        hist[data[i + 13]]++;
        hist[data[i + 14]]++;
        hist[data[i + 15]]++;
    }

    for (; i < n; i++)
        hist[data[i]]++;
}
