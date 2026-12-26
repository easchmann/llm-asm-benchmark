void histogram(long n, const long *data, long nbins, long *hist)
{
    /* Zero the histogram: initial contents are undefined. */
    for (long b = 0; b < nbins; b++)
        hist[b] = 0;

    /* Accumulate counts. Every data[i] is guaranteed to lie in [0, nbins-1]. */
    for (long i = 0; i < n; i++)
        hist[data[i]]++;
}
