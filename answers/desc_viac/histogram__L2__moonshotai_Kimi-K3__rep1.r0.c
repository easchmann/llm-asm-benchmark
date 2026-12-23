/*
 * histogram: count occurrences of each bin value.
 *
 * For small bin counts we accumulate into four private stack-resident
 * histograms.  This breaks the read-modify-write dependency chain that
 * otherwise forms when consecutive input values land in the same bin
 * (store-to-load forwarding stall), and behaves like a software
 * "multiple accumulator" unroll.  The four partial histograms are
 * summed into the output at the end.  For large bin counts the output
 * array itself is used directly.
 *
 * C11, no external dependencies.
 */

void histogram(long n, const long *data, long nbins, long *hist)
{
    long i, b;
    const long nblk = n & ~3L;   /* largest multiple of 4 that is <= n */

    if (nbins <= 256) {
        /* Four private histograms, L1-cache resident. */
        long h0[256], h1[256], h2[256], h3[256];
        const long *restrict d = data;

        for (b = 0; b < nbins; ++b) {
            h0[b] = 0;
            h1[b] = 0;
            h2[b] = 0;
            h3[b] = 0;
        }

        for (i = 0; i < nblk; i += 4) {
            ++h0[d[i]];
            ++h1[d[i + 1]];
            ++h2[d[i + 2]];
            ++h3[d[i + 3]];
        }
        for (; i < n; ++i)
            ++h0[d[i]];

        for (b = 0; b < nbins; ++b)
            hist[b] = h0[b] + h1[b] + h2[b] + h3[b];
    } else {
        long *restrict h = hist;
        const long *restrict d = data;

        for (b = 0; b < nbins; ++b)
            h[b] = 0;

        for (i = 0; i < nblk; i += 4) {
            ++h[d[i]];
            ++h[d[i + 1]];
            ++h[d[i + 2]];
            ++h[d[i + 3]];
        }
        for (; i < n; ++i)
            ++h[d[i]];
    }
}
