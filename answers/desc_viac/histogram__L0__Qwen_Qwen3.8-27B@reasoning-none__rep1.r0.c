void histogram(long n, const long *data, long nbins, long *hist)
{
    /* Zero out the histogram array */
    for (long b = 0; b < nbins; b++) {
        hist[b] = 0;
    }

    /* Accumulate counts */
    for (long i = 0; i < n; i++) {
        hist[data[i]]++;
    }
}
