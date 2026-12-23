/*
 * histogram: count how many times each value in [0, nbins) occurs in data.
 *
 *   hist[j] = number of i in [0, n) with data[i] == j
 *
 * Plain C11, no external library use.
 */

void histogram(long n, const long *data, long nbins, long *hist)
{
    long i, j;

    /*
     * Fast path for small bin counts: keep four independent partial
     * histograms in stack storage and process four input elements per
     * iteration, one per partial histogram.  This breaks the
     * load->increment->store dependency chain that would otherwise
     * serialize consecutive increments hitting the same bin.
     *
     * 4 x 512 x 8 bytes = 16 KiB of stack, well within typical limits.
     */
    if (nbins <= 512) {
        long part[4][512];

        for (j = 0; j < nbins; j++) {
            part[0][j] = 0;
            part[1][j] = 0;
            part[2][j] = 0;
            part[3][j] = 0;
        }

        i = 0;
        for (; i + 4 <= n; i += 4) {
            part[0][data[i + 0]]++;
            part[1][data[i + 1]]++;
            part[2][data[i + 2]]++;
            part[3][data[i + 3]]++;
        }
        for (; i < n; i++) {
            part[0][data[i]]++;
        }

        for (j = 0; j < nbins; j++) {
            hist[j] = part[0][j] + part[1][j] + part[2][j] + part[3][j];
        }
        return;
    }

    /* General path for large bin counts. */
    for (i = 0; i < nbins; i++) {
        hist[i] = 0;
    }

    i = 0;
    for (; i + 2 <= n; i += 2) {
        long a = data[i + 0];
        long b = data[i + 1];
        hist[a]++;
        hist[b]++;
    }
    for (; i < n; i++) {
        hist[data[i]]++;
    }
}
