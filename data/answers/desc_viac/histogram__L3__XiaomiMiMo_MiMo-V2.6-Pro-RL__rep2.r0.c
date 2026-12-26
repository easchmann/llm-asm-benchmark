/*
 * histogram(long n, const long *data, long nbins, long *hist)
 *
 *   hist[b] = number of i in [0, n) with data[i] == b,   b in [0, nbins).
 *
 * All samples lie in [0, nbins-1], data and hist do not overlap.
 * Plain C11; no standard library headers are required.
 */

void histogram(long n, const long *data, long nbins, long *hist)
{
    const long *restrict d = data;
    long *restrict h = hist;
    long b, i;

    /* One bin: every sample must be 0.  This also avoids a degenerate chain
       of dependent read-modify-writes on a single counter. */
    if (nbins == 1) {
        hist[0] = n;
        return;
    }

    /* ---- clear the result (unrolled so gcc vectorises the stores) -------- */
    for (b = 0; b + 8 <= nbins; b += 8) {
        h[b + 0] = 0;
        h[b + 1] = 0;
        h[b + 2] = 0;
        h[b + 3] = 0;
        h[b + 4] = 0;
        h[b + 5] = 0;
        h[b + 6] = 0;
        h[b + 7] = 0;
    }
    for (; b < nbins; b++) {
        h[b] = 0;
    }

    /* For a huge histogram the counters are no longer cache resident:
       reading the samples far ahead and prefetching their counter lines
       hides most of the memory latency. */
    const int big_hist  = (nbins > (1L << 17));   /* > 1 MiB of counters */
    const long pdist    = 256;                   /* prefetch distance     */
    const long pend     = n - (pdist + 7);       /* last prefetchable i   */

    const long end8 = n - (n & 7L);              /* largest multiple of 8 */

    /* ---- main counting loop -------------------------------------------- */
    for (i = 0; i < end8; i += 8) {

        if (big_hist && i <= pend) {
            __builtin_prefetch(&h[d[i + pdist + 0]], 1, 0);
            __builtin_prefetch(&h[d[i + pdist + 2]], 1, 0);
            __builtin_prefetch(&h[d[i + pdist + 4]], 1, 0);
            __builtin_prefetch(&h[d[i + pdist + 6]], 1, 0);
        }

        const long v0 = d[i + 0], v1 = d[i + 1], v2 = d[i + 2], v3 = d[i + 3];
        const long v4 = d[i + 4], v5 = d[i + 5], v6 = d[i + 6], v7 = d[i + 7];

        /* Eight equal samples would serialize on the store-to-load
           forwarding chain of one counter; add the run in a single update. */
        const long diff = (v0 ^ v1) | (v1 ^ v2) | (v2 ^ v3) | (v3 ^ v4) |
                          (v4 ^ v5) | (v5 ^ v6) | (v6 ^ v7);
        if (diff == 0) {
            h[v0] += 8;
            continue;
        }

        /* Eight otherwise independent increments. */
        h[v0]++;
        h[v1]++;
        h[v2]++;
        h[v3]++;
        h[v4]++;
        h[v5]++;
        h[v6]++;
        h[v7]++;
    }

    /* ---- tail ----------------------------------------------------------- */
    for (; i < n; i++) {
        h[d[i]]++;
    }
}
