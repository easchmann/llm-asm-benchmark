void histogram(long n, const long *data, long nbins, long *hist)
{
    long i;
    long b;

    /* Initialize histogram to zero */
    for (b = 0; b < nbins; b++) {
        hist[b] = 0;
    }

    /* Count occurrences */
    for (i = 0; i < n; i++) {
        hist[data[i]]++;
    }
}
