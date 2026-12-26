void histogram(long n, const long *data, long nbins, long *hist)
{
    long b;
    long i;

    for (b = 0; b < nbins; ++b) {
        hist[b] = 0;
    }

    for (i = 0; i < n; ++i) {
        ++hist[data[i]];
    }
}
