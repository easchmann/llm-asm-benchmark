/*
 * hist.c -- plain C11 histogram counter
 *
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * data : n values, each in [0, nbins-1]
 * hist : nbins output counters (output only, no overlap with data)
 */

void histogram(long n, const long *data, long nbins, long *hist)
{
    /* hist is output-only and both buffers are disjoint, so the copies may
       be marked restrict: this lets the compiler keep data in registers and
       schedule the load / update pairs freely. */
    long * restrict h = hist;
    const long * restrict d = data;
    long left, b;

    if (nbins == 1) {
        /* Every value in data must then be 0. */
        h[0] = n;
        return;
    }

    /* Clear the output counters. */
    for (b = 0; b < nbins; ++b)
        h[b] = 0;

    /* Count in groups of eight: loading all indices first exposes many
       independent accesses to the CPU at once and removes nearly all
       per-element loop overhead (counter update, branch, bounds check). */
    left = n;
    for (; left >= 8; left -= 8) {
        long v0 = d[0];
        long v1 = d[1];
        long v2 = d[2];
        long v3 = d[3];
        long v4 = d[4];
        long v5 = d[5];
        long v6 = d[6];
        long v7 = d[7];
        d += 8;

        ++h[v0];
        ++h[v1];
        ++h[v2];
        ++h[v3];
        ++h[v4];
        ++h[v5];
        ++h[v6];
        ++h[v7];
    }

    /* Remaining elements. */
    for (; left > 0; --left)
        ++h[*d++];
}
