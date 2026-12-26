/*
 * histogram.c
 *
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * Sets hist[0..nbins-1] to 0 and then counts the occurrences of every value
 * v in 0..nbins-1 that appears in data[0..n-1];  hist[v] gets the count.
 *
 * Plain C11 for gcc/x86-64 Linux.  No external library is needed (hence no
 * includes), no inline assembly, no SIMD intrinsics.  The single compiler
 * extension used is gcc's portable __builtin_prefetch, which is guarded and
 * compiles to nothing on compilers that do not provide it.
 *
 * Layout note: the hot random part of the work is the read-modify-write of
 * hist[data[i]].  Its cost is dominated by how well the accesses to hist
 * overlap, so the counting loop is
 *   - 8x unrolled (independent loads/stores -> plenty of memory-level
 *     parallelism for the out-of-order engine to exploit),
 *   - free of prefetch instructions when hist is small (L1/L2 resident),
 *   - decorated with software prefetches, kept at a distance so that the
 *     line is already present when it is needed, when hist is large.
 * The zeroing of hist is 16x unrolled so gcc turns the bulk of it into
 * vector stores.
 */

#if defined(__GNUC__)
#define HIST_PREFETCH(addr) __builtin_prefetch((addr), 1, 3) /* write intent */
#else
#define HIST_PREFETCH(addr) ((void)0)
#endif

void histogram(long n, const long *data, long nbins, long *hist)
{
    const long *restrict d = data;
    long *restrict h = hist;
    long i;

    /* ------------------------------------------------------------------
     * 1. clear the histogram
     * ------------------------------------------------------------------ */
    {
        long *restrict p = h;
        long k = nbins;

        while (k >= 16) {
            p[0]  = 0; p[1]  = 0; p[2]  = 0; p[3]  = 0;
            p[4]  = 0; p[5]  = 0; p[6]  = 0; p[7]  = 0;
            p[8]  = 0; p[9]  = 0; p[10] = 0; p[11] = 0;
            p[12] = 0; p[13] = 0; p[14] = 0; p[15] = 0;
            p += 16;
            k -= 16;
        }
        while (k >= 4) {
            p[0] = 0; p[1] = 0; p[2] = 0; p[3] = 0;
            p += 4;
            k -= 4;
        }
        while (k > 0) {
            *p++ = 0;
            --k;
        }
    }

    /* ------------------------------------------------------------------
     * 2. accumulate the counts
     * ------------------------------------------------------------------ */

    /* nbins == 1  =>  every data value is 0  =>  hist[0] == n */
    if (nbins == 1) {
        h[0] = n;
        return;
    }

    i = 0;

    /* Small histogram: everything lives in L1/L2, so keep the loop body
       minimal (no prefetch uops) and let the OOO core overlap the few
       remaining cache misses. */
    if (nbins <= 2048) {
        while (n - i >= 8) {
            ++h[d[i + 0]];
            ++h[d[i + 1]];
            ++h[d[i + 2]];
            ++h[d[i + 3]];
            ++h[d[i + 4]];
            ++h[d[i + 5]];
            ++h[d[i + 6]];
            ++h[d[i + 7]];
            i += 8;
        }
        while (i < n) {
            ++h[d[i]];
            ++i;
        }
        return;
    }

    /* Large histogram: random accesses into hist, so start them early with
       software prefetches to convert latency into bandwidth. */
    {
        const long dist = (nbins > 65536) ? 64 : 32;
        const long limit = n - dist;    /* valid only because n > dist below */

        if (limit > 0) {
            while (limit - i >= 8) {
                HIST_PREFETCH(&h[d[i +  0 + dist]]); ++h[d[i +  0]];
                HIST_PREFETCH(&h[d[i +  1 + dist]]); ++h[d[i +  1]];
                HIST_PREFETCH(&h[d[i +  2 + dist]]); ++h[d[i +  2]];
                HIST_PREFETCH(&h[d[i +  3 + dist]]); ++h[d[i +  3]];
                HIST_PREFETCH(&h[d[i +  4 + dist]]); ++h[d[i +  4]];
                HIST_PREFETCH(&h[d[i +  5 + dist]]); ++h[d[i +  5]];
                HIST_PREFETCH(&h[d[i +  6 + dist]]); ++h[d[i +  6]];
                HIST_PREFETCH(&h[d[i +  7 + dist]]); ++h[d[i +  7]];
                i += 8;
            }
            while (i < limit) {
                HIST_PREFETCH(&h[d[i + dist]]);
                ++h[d[i]];
                ++i;
            }
        }

        /* remainder: no valid prefetch target at full distance any more */
        while (i < n) {
            ++h[d[i]];
            ++i;
        }
    }
}
