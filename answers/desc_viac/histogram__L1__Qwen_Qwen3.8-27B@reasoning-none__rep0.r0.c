void histogram(long n, const long *data, long nbins, long *hist)
{
    long i;

    /* Zero out the histogram */
    for (i = 0; i < nbins; i++) {
        hist[i] = 0;
    }

    /* Accumulate counts */
    for (i = 0; i < n; i++) {
        hist[data[i]] += 1;
    }
}
