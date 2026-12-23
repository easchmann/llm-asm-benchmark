void histogram(long n, const long *data, long nbins, long *hist)
{
    /* Zero-initialize the output bins (initial contents are undefined). */
    for (long b = 0; b < nbins; ++b)
        hist[b] = 0;

    /* Each data element is guaranteed to be in [0, nbins-1]. */
    for (long i = 0; i < n; ++i)
        hist[data[i]] += 1;
}
