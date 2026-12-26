/*
 * histogram.c
 *
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 *   data[0 .. n-1]   : bin ids, each guaranteed to be in [0, nbins-1]
 *   hist[0 .. nbins-1]: output only (initial contents are undefined)
 *
 * hist[i] receives the number of times i occurs in data.
 */

void histogram(long n, const long *data, long nbins, long *hist)
{
    /*
     * Block-scope restrict-qualified copies of the two pointers: the caller
     * guarantees that the input and the output do not overlap, which lets the
     * compiler schedule the two reads/writes freely.  The public signature of
     * the function is left completely untouched.
     */
    const long *restrict d = data;
    long *restrict h = hist;
    long i;

    /* 1) hist is output only -> start from an all-zero histogram. */
    for (i = 0; i < nbins; ++i)
        h[i] = 0;

    /*
     * 2) Counting pass.  Every value is known to lie in [0, nbins-1], so the
     *    index needs no range check.  The body is unrolled by four: the four
     *    increments are independent memory locations, so up to four
     *    read-modify-write sequences can be in flight at the same time, and
     *    the loop overhead becomes negligible.
     *
     *    "i <= n - 4" is used instead of "i + 4 <= n" so that no overflow can
     *    occur when n is close to LONG_MAX (n >= 1 keeps n - 4 defined).
     */
    i = 0;
    for (; i <= n - 4; i += 4) {
        const long b0 = d[i + 0];
        const long b1 = d[i + 1];
        const long b2 = d[i + 2];
        const long b3 = d[i + 3];

        h[b0] += 1;
        h[b1] += 1;
        h[b2] += 1;
        h[b3] += 1;
    }

    /* 3) Remaining 0..3 elements. */
    for (; i < n; ++i)
        h[d[i]] += 1;
}
