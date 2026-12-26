/*
 * histogram - count how many times each value 0 .. nbins-1 occurs in data[].
 *   void histogram(long n, const long *data, long nbins, long *hist)
 *
 * Assumptions (they are guaranteed by the specification):
 *   - data has n elements, hist has nbins elements, both are longs
 *   - every data[i] lies in [0, nbins-1]
 *   - data and hist do not overlap, hist is output only, n >= 1, nbins >= 1
 *
 * Plain C11.  The only extension used is the GCC/Clang builtin
 * __builtin_prefetch (a compiler builtin, not inline assembly and not a SIMD
 * intrinsic); it is guarded so the file still compiles elsewhere.
 */

#if defined(__GNUC__)
#  define PREFETCH_FOR_WRITE(p) __builtin_prefetch((p), 1, 1)
#else
#  define PREFETCH_FOR_WRITE(p) ((void)0)
#endif

void histogram(long n, const long *data, long nbins, long *hist)
{
    /*
     * The spec says data and hist never overlap; 'restrict' passes this fact to
     * the compiler so it never has to assume a store to h[] can disturb a load
     * from d[] (and vice versa).
     */
    long * restrict h = hist;
    const long * restrict d = data;
    long i;

    /* Trivial case: there is a single bin, so all n items fall into it. */
    if (nbins == 1) {
        h[0] = n;
        return;
    }

    /*
     * hist is output only: start from all zeros.  This is a plain sequential
     * store loop and gcc turns it into vector stores.
     */
    for (i = 0; i < nbins; ++i)
        h[i] = 0;

    if (n <= 0)
        return;

    /*
     * A histogram of >= 32768 bins is >= 256 KiB, i.e. it no longer fits in the
     * L1/L2 caches.  Then the random accesses to h[] dominate the run time and
     * it pays to request bins well ahead of time.  For a small histogram every
     * bin is already cached and the prefetch would only cost cycles.
     */
    const int large_hist = (nbins >= 32768L);

    /*
     * Main loop: 8 items per iteration.  The unrolling gives the CPU several
     * independent (bin) accesses to work on at once, which is what hides the
     * cache latency of a random histogram update.  The loads of the indices are
     * all done up front, so the read-modify-writes can be issued back to back.
     */
    for (i = 0; i <= n - 8; i += 8) {
        const long b0 = d[i + 0];
        const long b1 = d[i + 1];
        const long b2 = d[i + 2];
        const long b3 = d[i + 3];
        const long b4 = d[i + 4];
        const long b5 = d[i + 5];
        const long b6 = d[i + 6];
        const long b7 = d[i + 7];

        h[b0] += 1;
        h[b1] += 1;
        h[b2] += 1;
        h[b3] += 1;
        h[b4] += 1;
        h[b5] += 1;
        h[b6] += 1;
        h[b7] += 1;

        /* d[i+16] is in range as long as i <= n-17 (guard keeps us in bounds). */
        if (large_hist && i <= n - 17)
            PREFETCH_FOR_WRITE(&h[d[i + 16]]);
    }

    /* Tail: at most 7 items. */
    for (; i < n; ++i)
        ++h[d[i]];
}
