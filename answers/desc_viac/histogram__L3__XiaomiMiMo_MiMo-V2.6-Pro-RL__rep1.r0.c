/*
 * histogram.c
 *
 *     void histogram(long n, const long *data, long nbins, long *hist);
 *
 * hist[b] receives the number of times the value b occurs in data, for
 * 0 <= b < nbins.  Every value in data lies in [0, nbins-1].
 *
 * Algorithm
 * ---------
 * A naive loop executes  hist[x]++  as a load / increment / store to the very
 * same address.  Whenever two nearby elements of `data` hold the same value the
 * second load must wait for the first store (store-forwarding latency is about
 * 5-6 cycles), so such dependency chains cap the loop at roughly five cycles per
 * element even though almost no work is done.
 *
 * To avoid this, the destination is never incremented directly.  Instead we keep
 * up to eight private histograms of `nbins` counters and spread the elements of
 * `data` round-robin over them.  Consecutive equal values then touch eight
 * different addresses, the chains advance in parallel and the loop only needs
 * ~one cycle per element (2 loads + 1 store).  The private histograms are added
 * into the caller's buffer afterwards.
 *
 * The private histograms are stored in a fixed 16 KiB block of stack memory (no
 * dynamic allocation is used).  When nbins does not fit into that block, or n is
 * too small to amortise the extra zeroing and merging, the direct loop is used.
 */

#define SCRATCH_LONGS 2048

void histogram(long n, const long *data, long nbins, long *hist)
{
    long i, b, tail, m, stride, npart;

    /* hist is output only: initialise it (this also covers n < 1). */
    for (b = 0; b < nbins; ++b) hist[b] = 0;
    if (n < 1) return;

    /* stride is rounded up to a multiple of 8 longs so that the private
       histograms start on 64-byte boundaries whenever `scratch` does.        */
    stride = (nbins + 7) & ~7L;

    /* Choose how many private histograms to use (1, 2, 4 or 8). */
    npart = 1;
    if (nbins <= SCRATCH_LONGS && n >= 64 * nbins) {
        if      (8 * stride <= SCRATCH_LONGS) npart = 8;
        else if (4 * stride <= SCRATCH_LONGS) npart = 4;
        else if (2 * stride <= SCRATCH_LONGS) npart = 2;
    }

    /* ------------- no private histograms needed: plain counting ---------- */
    if (npart == 1) {
        const long *d = data;
        for (i = 0; i < n; ++i) hist[d[i]]++;
        return;
    }

    /* --------------------------- private path --------------------------- */
    tail = n % npart;
    m = n - tail;

    {
        long scratch[SCRATCH_LONGS];
        const long *d = data;
        long v0, v1, v2, v3, v4, v5, v6, v7;

        for (i = 0; i < npart * stride; ++i) scratch[i] = 0;

        if (npart == 8) {
            long *s0 = scratch,             *s1 = scratch +     stride,
                 *s2 = scratch + 2 * stride, *s3 = scratch + 3 * stride,
                 *s4 = scratch + 4 * stride, *s5 = scratch + 5 * stride,
                 *s6 = scratch + 6 * stride, *s7 = scratch + 7 * stride;
            long *t[8] = {s0, s1, s2, s3, s4, s5, s6, s7};

            for (i = 0; i < tail; ++i) {
                v0 = d[i];
                t[i][v0]++;
            }
            d += tail;

            for (i = 0; i < m; i += 8) {
                v0 = d[i + 0]; v1 = d[i + 1]; v2 = d[i + 2]; v3 = d[i + 3];
                v4 = d[i + 4]; v5 = d[i + 5]; v6 = d[i + 6]; v7 = d[i + 7];

                s0[v0]++; s1[v1]++; s2[v2]++; s3[v3]++;
                s4[v4]++; s5[v5]++; s6[v6]++; s7[v7]++;
            }

            for (b = 0; b < nbins; ++b)
                hist[b] += s0[b] + s1[b] + s2[b] + s3[b] +
                           s4[b] + s5[b] + s6[b] + s7[b];

        } else if (npart == 4) {
            long *s0 = scratch,             *s1 = scratch +     stride,
                 *s2 = scratch + 2 * stride, *s3 = scratch + 3 * stride;
            long *t[4] = {s0, s1, s2, s3};

            for (i = 0; i < tail; ++i) {
                v0 = d[i];
                t[i][v0]++;
            }
            d += tail;

            for (i = 0; i < m; i += 4) {
                v0 = d[i + 0]; v1 = d[i + 1];
                v2 = d[i + 2]; v3 = d[i + 3];

                s0[v0]++; s1[v1]++; s2[v2]++; s3[v3]++;
            }

            for (b = 0; b < nbins; ++b)
                hist[b] += s0[b] + s1[b] + s2[b] + s3[b];

        } else { /* npart == 2 */
            long *s0 = scratch;
            long *s1 = scratch + stride;
            long *t[2] = {s0, s1};

            for (i = 0; i < tail; ++i) {
                v0 = d[i];
                t[i][v0]++;
            }
            d += tail;

            for (i = 0; i < m; i += 2) {
                v0 = d[i + 0]; v1 = d[i + 1];
                s0[v0]++; s1[v1]++;
            }

            for (b = 0; b < nbins; ++b)
                hist[b] += s0[b] + s1[b];
        }
    }
}
