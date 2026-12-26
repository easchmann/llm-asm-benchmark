void histogram(long n, const long *data, long nbins, long *hist)
{
    long i;

    for (i = 0; i < nbins; ++i) {
        hist[i] = 0;
    }

    for (i = 0; i < n; ++i) {
        hist[data[i]] += 1;
    }
}
