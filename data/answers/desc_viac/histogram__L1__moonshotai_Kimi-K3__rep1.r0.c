void histogram(long n, const long *data, long nbins, long *hist)
{
    /* Zero out the histogram bins. */
    for (long j = 0; j < nbins; j++)
        hist[j] = 0;

    /* Each data value is guaranteed to be in [0, nbins-1],
       so it can be used directly as a bin index. */
    for (long i = 0; i < n; i++)
        hist[data[i]] += 1;
}
