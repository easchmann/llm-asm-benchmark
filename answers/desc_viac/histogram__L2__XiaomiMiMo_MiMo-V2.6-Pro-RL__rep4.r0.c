/* histogram.c
 *
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * Computes   hist[b] = |{ i : data[i] = b }|   for 0 <= b < nbins.
 * Every value of data is assumed to lie in [0, nbins-1]; hist is written
 * from scratch.
 *
 * Implementation notes
 * --------------------
 * The obvious loop
 *
 *     for (i = 0; i < n; ++i) ++hist[data[i]];
 *
 * is throttled by the dependencies between successive bin updates.  Every
 * update is a load-modify-store at a data dependent address, and the load
 * must pick up the value that the previous update to the same bin just
 * wrote.  That store-to-load forwarding costs ~5 cycles on x86-64, so the
 * moment two hits of the same bin are near each other (small nbins, or
 * bursts / repeated values in `data`) the loop runs at several cycles per
 * input element even though the machine could retire one update per cycle.
 *
 * Fix: keep several *independent* partial histograms and give each input
 * element its own one.  Element data[L*i + k] updates partial table k, so
 * the L updates of one unrolled iteration never touch the same memory: no
 * load waits on a store, all L updates overlap, and even a long run of
 * equal values is spread over L tables instead of forming a single latency
 * chain.  Afterwards the L tables are summed into `hist`.
 *
 * The price is O(L*nbins) extra work (zeroing + merging) while the main
 * loop gets up to L times faster whenever bin updates collide.  So we take
 * that path only when n is a healthy multiple of nbins and the L partial
 * tables fit in a small scratch buffer (- and therefore in the L1/L2 cache).
 * For large nbins the plain loop is used instead: updates rarely collide
 * there, and duplicating a large table would only add cache pressure.
 *
 * Plain C11, no external calls.
 */

#define SCRATCH_LONGS 2048        /* 16 KiB of workspace for partial tables */

void histogram(long n, const long *data, long nbins, long *hist)
{
    const long *restrict d = data;
    long *restrict h = hist;
    long i, b;

    if (nbins <= 512 && n >= 16 * nbins) {
        long t[SCRATCH_LONGS];
        const long *p, *e;

        if (nbins <= 256) {
            /* 8 independent partial histograms (8*256 <= 2048 slots) */
            long *a0 = t + 0 * nbins, *a1 = t + 1 * nbins, *a2 = t + 2 * nbins,
                 *a3 = t + 3 * nbins, *a4 = t + 4 * nbins, *a5 = t + 5 * nbins,
                 *a6 = t + 6 * nbins, *a7 = t + 7 * nbins;

            for (b = 0; b < 8 * nbins; ++b)
                t[b] = 0;

            p = d;
            e = d + (n & ~7L);
            while (p != e) {
                ++a0[p[0]];
                ++a1[p[1]];
                ++a2[p[2]];
                ++a3[p[3]];
                ++a4[p[4]];
                ++a5[p[5]];
                ++a6[p[6]];
                ++a7[p[7]];
                p += 8;
            }

            e = d + n;
            for (; p != e; ++p)          /* at most 7 leftover elements */
                ++a0[*p];

            for (b = 0; b < nbins; ++b)
                h[b] = a0[b] + a1[b] + a2[b] + a3[b]
                     + a4[b] + a5[b] + a6[b] + a7[b];
        } else {
            /* 4 independent partial histograms (4*512 <= 2048 slots) */
            long *a0 = t + 0 * nbins, *a1 = t + 1 * nbins,
                 *a2 = t + 2 * nbins, *a3 = t + 3 * nbins;

            for (b = 0; b < 4 * nbins; ++b)
                t[b] = 0;

            p = d;
            e = d + (n & ~3L);
            while (p != e) {
                ++a0[p[0]];
                ++a1[p[1]];
                ++a2[p[2]];
                ++a3[p[3]];
                p += 4;
            }

            e = d + n;
            for (; p != e; ++p)          /* at most 3 leftover elements */
                ++a0[*p];

            for (b = 0; b < nbins; ++b)
                h[b] = a0[b] + a1[b] + a2[b] + a3[b];
        }
    } else {
        /* Plain path: single table, already optimal for large nbins. */
        for (b = 0; b < nbins; ++b)
            h[b] = 0;

        for (i = 0; i < n; ++i)
            ++h[d[i]];
    }
}
