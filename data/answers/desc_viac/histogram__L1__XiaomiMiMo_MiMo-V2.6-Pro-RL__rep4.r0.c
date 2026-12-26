/*
 * histogram(long n, const long *data, long nbins, long *hist)
 *
 * hist[j] = number of indices i in [0, n) with data[i] == j,  0 <= j < nbins.
 * Every value in data is in [0, nbins-1]; hist is an output only.
 *
 * Implementation notes
 * --------------------
 * The parameters keep the required signature; the restricted local views d / h
 * tell the compiler that data and hist never overlap (they don't), so loads of
 * data are not forced to stay ordered behind the updates of hist.
 *
 * Three situations are treated separately:
 *   - nbins == 1:          the answer is trivially hist[0] = n.
 *   - few bins, many samples: updates are spread over four independent partial
 *     histograms kept in 2 KiB of L1 cache, then added together.  Consecutive
 *     updates almost never touch the same counter, which removes the
 *     store-to-load forwarding stalls a single counter chain suffers from.
 *   - huge histogram:      the updates become random accesses to memory, so the
 *     loop leads itself with software prefetches.
 * Everything else falls through to a plain unrolled counting loop.
 */

void histogram(long n, const long *data, long nbins, long *hist)
{
    const long * restrict d = data;
    long * restrict h = hist;
    long i, j;

    /* Everything lands in a single bin. */
    if (nbins == 1) {
        h[0] = n;
        return;
    }

    /*
     * Few bins and at least 8 samples per bin: count into four independent
     * partial histograms and sum them up (data values stay below nbins <= 64).
     */
    if (nbins <= 64 && n >= 8 * nbins) {
        long a0[64], a1[64], a2[64], a3[64];

        for (j = 0; j < nbins; ++j) {
            a0[j] = 0;
            a1[j] = 0;
            a2[j] = 0;
            a3[j] = 0;
        }

        {
            const long m = n & ~3L;      /* largest multiple of 4 <= n */

            for (i = 0; i < m; i += 4) {
                ++a0[d[i]];
                ++a1[d[i + 1]];
                ++a2[d[i + 2]];
                ++a3[d[i + 3]];
            }
            for (; i < n; ++i) {
                ++a0[d[i]];
            }
        }

        for (j = 0; j < nbins; ++j) {
            h[j] = a0[j] + a1[j] + a2[j] + a3[j];
        }

        return;
    }

    /* Clear the output. */
    for (j = 0; j < nbins; ++j) {
        h[j] = 0;
    }

    /*
     * Very large histogram: every update is likely to miss in the caches, so
     * prefetch the counters an iteration's distance ahead (never past the end
     * of data).
     */
    if (nbins >= (1L << 20) && n > 4096) {
        const long P = 128;
        const long lim = n - P;

        for (i = 0; i + 4 <= lim; i += 4) {
            __builtin_prefetch(&h[d[i + P]], 0, 2);
            __builtin_prefetch(&h[d[i + 1 + P]], 0, 2);
            __builtin_prefetch(&h[d[i + 2 + P]], 0, 2);
            __builtin_prefetch(&h[d[i + 3 + P]], 0, 2);

            ++h[d[i]];
            ++h[d[i + 1]];
            ++h[d[i + 2]];
            ++h[d[i + 3]];
        }
        for (; i < n; ++i) {
            ++h[d[i]];
        }

        return;
    }

    /* General case: plain unrolled counting loop. */
    {
        const long m = n & ~3L;

        for (i = 0; i < m; i += 4) {
            ++h[d[i]];
            ++h[d[i + 1]];
            ++h[d[i + 2]];
            ++h[d[i + 3]];
        }
        for (; i < n; ++i) {
            ++h[d[i]];
        }
    }
}
