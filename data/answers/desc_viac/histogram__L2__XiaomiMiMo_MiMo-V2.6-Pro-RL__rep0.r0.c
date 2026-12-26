/*
 * hist.c
 *
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * Computes, for every bin b with 0 <= b < nbins,
 *
 *     hist[b] = |{ i : 0 <= i < n  and  data[i] == b }|
 *
 * Contract honoured by this implementation:
 *   - exactly the requested C signature,
 *   - 0 <= data[i] <= nbins-1 for all i (no bounds checks are emitted),
 *   - data and hist never overlap (expressed with 'restrict'),
 *   - hist is written in full before it is read,
 *   - plain C11, no inline asm, no intrinsics, no standard headers needed.
 *
 * The code is a bit defensive about n <= 0 / nbins <= 0 as well: the
 * histogram of an empty data set is "all zeros", which is what is produced.
 *
 * Strategy
 * --------
 * 1. Zero the nbins output words with an unrolled store loop.
 * 2. nbins == 1 needs no counting at all: hist[0] = n.
 * 3. If the bin range is small and there is enough data, the counting is
 *    done into four independent partial histograms (one per element of a
 *    4x unrolled loop) and merged afterwards.  Consecutive increments that
 *    hit the same bin then no longer form one long store-forwarding
 *    dependency chain, so even badly skewed data runs at memory issue rate.
 * 4. Otherwise the plain, unrolled scatter loop is used; the four
 *    increments per iteration are independent, which gives the processor
 *    enough memory level parallelism to hide cache/DRAM latency when the
 *    bin array does not fit in cache.
 */

#define HG_PARTS      4          /* number of partial histograms        */
#define HG_SMALL_BINS 256        /* largest bin range for path (3)      */

void histogram(long n, const long *data, long nbins, long *hist)
{
    long *restrict h = hist;
    const long *restrict d = data;
    long b, i;

    if (nbins <= 0) {
        return;
    }

    /* ---- 1. clear the output histogram (unrolled zero stores) -------- */
    b = 0;
    for (; b + 8 <= nbins; b += 8) {
        h[b + 0] = 0; h[b + 1] = 0; h[b + 2] = 0; h[b + 3] = 0;
        h[b + 4] = 0; h[b + 5] = 0; h[b + 6] = 0; h[b + 7] = 0;
    }
    for (; b < nbins; ++b) {
        h[b] = 0;
    }

    if (n <= 0) {
        return;
    }

    /* ---- 2. a single bin: every value is 0 -------------------------- */
    if (nbins == 1) {
        h[0] = n;
        return;
    }

    /*
     * ---- 3. few bins and enough elements: four partial histograms ----
     * p0 receives elements 0,4,8,... p1 elements 1,5,9,... etc.  All
     * p*[] accesses are provably free of aliasing with d[] and h[].
     */
    if (nbins <= HG_SMALL_BINS && n >= 32 * nbins) {
        long p0[HG_SMALL_BINS], p1[HG_SMALL_BINS];
        long p2[HG_SMALL_BINS], p3[HG_SMALL_BINS];

        for (b = 0; b < nbins; ++b) {
            p0[b] = 0; p1[b] = 0; p2[b] = 0; p3[b] = 0;
        }

        i = 0;
        {
            long lim = n - 3;
            for (; i < lim; i += 4) {
                p0[d[i + 0]]++;
                p1[d[i + 1]]++;
                p2[d[i + 2]]++;
                p3[d[i + 3]]++;
            }
        }
        /* i is a multiple of 4 and 0 <= n - i <= 3 here */
        {
            long r = n - i;
            if (r > 0) { p0[d[i + 0]]++; }
            if (r > 1) { p1[d[i + 1]]++; }
            if (r > 2) { p2[d[i + 2]]++; }
        }

        for (b = 0; b < nbins; ++b) {
            h[b] = p0[b] + p1[b] + p2[b] + p3[b];
        }
        return;
    }

    /* ---- 4. general case: direct scatter, 4x unrolled ---------------- */
    i = 0;
    {
        long lim = n - 3;
        for (; i < lim; i += 4) {
            long v0 = d[i + 0];
            long v1 = d[i + 1];
            long v2 = d[i + 2];
            long v3 = d[i + 3];
            h[v0]++;
            h[v1]++;
            h[v2]++;
            h[v3]++;
        }
    }
    for (; i < n; ++i) {
        h[d[i]]++;
    }
}
