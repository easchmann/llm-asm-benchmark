void histogram(long n, const long *data, long nbins, long *hist)
{
    for (long bin = 0; bin < nbins; ++bin) {
        hist[bin] = 0;
    }

    for (long i = 0; i < n; ++i) {
        hist[data[i]] += 1;
    }
}
