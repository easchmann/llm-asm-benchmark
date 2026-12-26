/* call-id: 035281 */

void histogram(long n, const long *data, long nbins, long *hist)
{
    /* The caller guarantees that data and hist do not overlap. */
    const long *restrict d = data;
    long *restrict h = hist;

    /* Zero the output bins (initial contents are undefined). */
    long b = 0;
    for (; b + 8 <= nbins; b += 8) {
        h[b + 0] = 0;
        h[b + 1] = 0;
        h[b + 2] = 0;
        h[b + 3] = 0;
        h[b + 4] = 0;
        h[b + 5] = 0;
        h[b + 6] = 0;
        h[b + 7] = 0;
    }
    for (; b < nbins; b++)
        h[b] = 0;

    /*
     * Count four elements per iteration.  Equal adjacent indices are
     * coalesced, and long runs of the same bin are counted with a single
     * histogram update, which avoids long store->load dependency chains
     * on a single bin.
     */
    long i = 0;
    while (i + 4 <= n) {
        long v0 = d[i + 0];
        long v1 = d[i + 1];
        long v2 = d[i + 2];
        long v3 = d[i + 3];

        if (v0 == v1) {
            if (v0 == v2 && v0 == v3) {
                /* Run of identical bin indices: tally it in one update. */
                long cnt = 4;
                i += 4;
                while (i < n && d[i] == v0) {
                    cnt++;
                    i++;
                }
                h[v0] += cnt;
            } else if (v2 == v3) {
                h[v0] += 2;
                h[v2] += 2;
                i += 4;
            } else {
                h[v0] += 2;
                h[v2]++;
                h[v3]++;
                i += 4;
            }
        } else if (v2 == v3) {
            h[v0]++;
            h[v1]++;
            h[v2] += 2;
            i += 4;
        } else {
            h[v0]++;
            h[v1]++;
            h[v2]++;
            h[v3]++;
            i += 4;
        }
    }

    /* Tail elements. */
    while (i < n) {
        h[d[i]]++;
        i++;
    }
}
