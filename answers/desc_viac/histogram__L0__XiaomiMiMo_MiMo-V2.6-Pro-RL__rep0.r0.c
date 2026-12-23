/*
 * histogram.c
 *
 *     void histogram(long n, const long *data, long nbins, long *hist)
 *
 * Counts how many elements of data[] fall in each bin and writes the
 * result to hist[].  Contract:
 *     - n >= 1, nbins >= 1
 *     - data has n entries, every entry in [0, nbins-1]
 *     - hist has nbins entries, contents undefined on entry
 *     - data[] and hist[] do not overlap
 *
 * Plain C11, no headers required.
 */

void histogram(long n, const long *data, long nbins, long *hist)
{
    /*
     * Local restrict copies: the caller promised that data[] and hist[]
     * never overlap, so the compiler may keep the loads of data[] fully
     * independent from the read-modify-writes to hist[].  (Both pointers
     * have "long" base type, so without restrict the compiler must assume
     * each store could modify a not-yet-read entry of data[].)
     */
    long * restrict h        = hist;
    const long * restrict d  = data;

    long b, i, lim;

    /* Degenerate case: with one bin every element belongs to it. */
    if (nbins == 1) {
        h[0] = n;
        return;
    }

    /* ------------------------------------------------------------------
     * 1) Clear the output.
     *
     * Four zero stores per iteration: keeps the scalar fallback free of
     * per-element loop overhead and gives the vectoriser a clean pattern.
     * ----------------------------------------------------------------*/
    lim = nbins & ~3L;
    for (b = 0; b < lim; b += 4) {
        h[b]     = 0;
        h[b + 1] = 0;
        h[b + 2] = 0;
        h[b + 3] = 0;
    }
    for (; b < nbins; ++b)
        h[b] = 0;

    /* ------------------------------------------------------------------
     * 2) Counting pass.
     *
     * Eight elements per iteration.  The eight increments are independent
     * of each other (different, data-dependent addresses), so the CPU can
     * keep several load/add/store chains in flight at once, and the loop
     * bookkeeping is paid only once per eight elements.
     * ----------------------------------------------------------------*/
    lim = n & ~7L;                      /* largest multiple of 8 <= n  */
    for (i = 0; i < lim; i += 8) {
        h[d[i]]     += 1;
        h[d[i + 1]] += 1;
        h[d[i + 2]] += 1;
        h[d[i + 3]] += 1;
        h[d[i + 4]] += 1;
        h[d[i + 5]] += 1;
        h[d[i + 6]] += 1;
        h[d[i + 7]] += 1;
    }

    /* Remaining up to 7 elements. */
    for (; i < n; ++i)
        h[d[i]] += 1;
}
