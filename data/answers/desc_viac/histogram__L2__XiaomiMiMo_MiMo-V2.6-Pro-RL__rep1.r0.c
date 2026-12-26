/*
 * histogram(n, data, nbins, hist)
 *
 *     hist[b] = |{ i : data[i] == b }|      for 0 <= b < nbins
 *
 * Every data value lies in [0, nbins-1]; the whole output array is
 * written (bins that never occur are set to 0).  No library is needed.
 */

void histogram(long n, const long *data, long nbins, long *hist)
{
    const long * restrict d = data;
    long * restrict h = hist;

    /*
     * How many independent accumulators to use (1, 2, 4 or 8).
     *
     * "h[d[i]]++" is a read-modify-write through memory: when two values
     * land in the same bin, the second one must wait for the store of the
     * first, which serialises the loop on the store-to-load forwarding
     * latency (badly so for skewed data or few bins).  Spreading the
     * increments over K disjoint copies of the histogram removes that
     * dependency; the copies are summed at the end.
     *
     * The copies cost memory and O(K*nbins) extra work, so pick the
     * largest K in {1,2,4,8} with
     *     K*nbins <= 4096 longs (32 KiB, fits in L1)   and
     *     K*nbins <= n/8       (bookkeeping well below n).
     */
    long K;
    if (nbins <= 512 && n >= 64L * nbins) {         /* 8 * 512  = 4096 */
        K = 8;
    } else if (nbins <= 1024 && n >= 32L * nbins) { /* 4 * 1024 = 4096 */
        K = 4;
    } else if (nbins <= 2048 && n >= 16L * nbins) { /* 2 * 2048 = 4096 */
        K = 2;
    } else {
        K = 1;
    }

    if (K == 1) {
        /* Single accumulator: count straight into the caller's array. */
        long b, i;

        for (b = 0; b < nbins; ++b) {
            h[b] = 0;
        }

        for (i = 0; i <= n - 8; i += 8) {
            h[d[i + 0]]++; h[d[i + 1]]++; h[d[i + 2]]++; h[d[i + 3]]++;
            h[d[i + 4]]++; h[d[i + 5]]++; h[d[i + 6]]++; h[d[i + 7]]++;
        }
        for (; i < n; ++i) {
            h[d[i]]++;
        }
        return;
    }

    /* K >= 2: K independent histograms, distributed over them, then summed. */
    {
        long tmp[K][nbins];        /* VLA: at most 4096 longs (32 KiB) */
        long b, i, k;

        for (k = 0; k < K; ++k) {
            for (b = 0; b < nbins; ++b) {
                tmp[k][b] = 0;
            }
        }

        if (K == 8) {
            for (i = 0; i <= n - 8; i += 8) {
                tmp[0][d[i + 0]]++; tmp[1][d[i + 1]]++; tmp[2][d[i + 2]]++; tmp[3][d[i + 3]]++;
                tmp[4][d[i + 4]]++; tmp[5][d[i + 5]]++; tmp[6][d[i + 6]]++; tmp[7][d[i + 7]]++;
            }
            for (; i < n; ++i) {
                tmp[i & 7][d[i]]++;
            }
        } else if (K == 4) {
            for (i = 0; i <= n - 8; i += 8) {
                tmp[0][d[i + 0]]++; tmp[1][d[i + 1]]++; tmp[2][d[i + 2]]++; tmp[3][d[i + 3]]++;
                tmp[0][d[i + 4]]++; tmp[1][d[i + 5]]++; tmp[2][d[i + 6]]++; tmp[3][d[i + 7]]++;
            }
            for (; i < n; ++i) {
                tmp[i & 3][d[i]]++;
            }
        } else {
            for (i = 0; i <= n - 8; i += 8) {
                tmp[0][d[i + 0]]++; tmp[1][d[i + 1]]++; tmp[0][d[i + 2]]++; tmp[1][d[i + 3]]++;
                tmp[0][d[i + 4]]++; tmp[1][d[i + 5]]++; tmp[0][d[i + 6]]++; tmp[1][d[i + 7]]++;
            }
            for (; i < n; ++i) {
                tmp[i & 1][d[i]]++;
            }
        }

        /* Combine the K partial histograms. */
        for (b = 0; b < nbins; ++b) {
            long s = 0;
            for (k = 0; k < K; ++k) {
                s += tmp[k][b];
            }
            h[b] = s;
        }
    }
}
