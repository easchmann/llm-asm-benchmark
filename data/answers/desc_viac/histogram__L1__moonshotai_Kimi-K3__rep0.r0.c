/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * hist[j] is set to the number of i in [0, n) with data[i] == j.
 *
 * Two strategies are used:
 *
 *  - When the histogram is small enough to replicate on the stack and
 *    there are enough samples, count into several independent partial
 *    histograms and merge them at the end.  Consecutive samples go to
 *    different partial histograms, which breaks the load->add->store
 *    dependency chain that forms whenever the same bin is hit while a
 *    previous update of that bin is still in flight.
 *
 *  - Otherwise count in place, folding pairs of adjacent equal values
 *    into a single += 2 update, which shortens the dependency chain
 *    for heavily skewed data.
 *
 * Plain C11, no library includes, no intrinsics, no inline assembly.
 */

#define HIST_NPART 4        /* number of partial histograms              */
#define HIST_MAXPB 16384    /* largest nbins using partial histograms;   */
                            /* stack use is HIST_NPART*HIST_MAXPB*8 =    */
                            /* 512 KiB in the worst case                 */

void histogram(long n, const long *data, long nbins, long *hist)
{
    long i, j;

    if (nbins <= HIST_MAXPB && n >= 4 * nbins) {
        long part[HIST_NPART][HIST_MAXPB];
        long *p0 = part[0];
        long *p1 = part[1];
        long *p2 = part[2];
        long *p3 = part[3];

        for (int k = 0; k < HIST_NPART; k++) {
            long *p = part[k];
            for (j = 0; j < nbins; j++)
                p[j] = 0;
        }

        for (i = 0; i + 4 <= n; i += 4) {
            long d0 = data[i];
            long d1 = data[i + 1];
            long d2 = data[i + 2];
            long d3 = data[i + 3];
            p0[d0] += 1;
            p1[d1] += 1;
            p2[d2] += 1;
            p3[d3] += 1;
        }
        for (; i < n; i++)
            p0[data[i]] += 1;

        for (j = 0; j < nbins; j++)
            hist[j] = p0[j] + p1[j] + p2[j] + p3[j];
    } else {
        for (j = 0; j < nbins; j++)
            hist[j] = 0;

        for (i = 0; i + 2 <= n; i += 2) {
            long a = data[i];
            long b = data[i + 1];
            if (a == b) {
                hist[a] += 2;
            } else {
                hist[a] += 1;
                hist[b] += 1;
            }
        }
        if (i < n)
            hist[data[i]] += 1;
    }
}
