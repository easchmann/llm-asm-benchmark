/*
 * histogram.c
 *
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * hist[b] = |{ i : data[i] == b }| for 0 <= b < nbins.
 *
 * Contract assumed (given in the specification):
 *   - n, nbins >= 1
 *   - 0 <= data[i] <= nbins - 1 for all i
 *   - data and hist do not overlap
 *   - hist is output only
 *
 * Plain C11, no library headers needed.
 */

void histogram(long n, const long *data, long nbins, long *hist)
{
    /* The specification guarantees that the two arrays never overlap, so we
       may treat them as independent objects.  `restrict` lets the compiler
       schedule the histogram updates freely around the (read-only) loads. */
    long *restrict h = hist;
    const long *restrict d = data;

    /* hist is output only and its previous contents are undefined: it must
       be cleared entirely before counting (every bin must end up correct,
       also the ones that are never hit). */
    for (long b = 0; b < nbins; ++b) {
        h[b] = 0;
    }

    /* If there is a single bin, every element of data is 0 by contract, so
       there is no reason to scan the input. */
    if (nbins == 1) {
        h[0] = n;
        return;
    }

    long i = 0;

    /* Main loop, unrolled by 8: the eight bin indices are fetched first so
       that the CPU sees several independent read-modify-write updates at
       once and can keep many of them in flight.

       The bounds tests are written as i <= n - k with n >= n - k, never as
       i + k < n, so no signed overflow can ever occur. */
    while (i <= n - 8) {
        long v0 = d[i + 0];
        long v1 = d[i + 1];
        long v2 = d[i + 2];
        long v3 = d[i + 3];
        long v4 = d[i + 4];
        long v5 = d[i + 5];
        long v6 = d[i + 6];
        long v7 = d[i + 7];

        h[v0] += 1;
        h[v1] += 1;
        h[v2] += 1;
        h[v3] += 1;
        h[v4] += 1;
        h[v5] += 1;
        h[v6] += 1;
        h[v7] += 1;

        i += 8;
    }

    /* One more unrolled pass for the remainder. */
    while (i <= n - 4) {
        long v0 = d[i + 0];
        long v1 = d[i + 1];
        long v2 = d[i + 2];
        long v3 = d[i + 3];

        h[v0] += 1;
        h[v1] += 1;
        h[v2] += 1;
        h[v3] += 1;

        i += 4;
    }

    /* Scalar tail. */
    for (; i < n; ++i) {
        h[d[i]] += 1;
    }
}
