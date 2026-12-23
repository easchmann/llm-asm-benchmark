/* Histogram of values in data[0..n-1], where each value is in [0, nbins-1].
   hist[b] receives the count of occurrences of value b. */

void histogram(long n, const long *data, long nbins, long *hist)
{
    /* Zero the output histogram first (its initial contents are undefined). */
    for (long b = 0; b < nbins; b++)
        hist[b] = 0;

    /* Accumulate counts. Every data[i] is guaranteed to be within
       [0, nbins-1], so no bounds checking is needed. */
    for (long i = 0; i < n; i++)
        hist[data[i]]++;
}
