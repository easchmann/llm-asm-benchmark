void histogram(long n, const long *data, long nbins, long *hist)
{
    /* hist's initial contents are undefined: zero it first. */
    for (long b = 0; b < nbins; ++b) {
        hist[b] = 0;
    }

    for (long i = 0; i < n; ++i) {
        long v = data[i];
        /* Every value is guaranteed to be in [0, nbins-1], but guard
           against pathological inputs to stay memory-safe. */
        if (v >= 0 && v < nbins) {
            hist[v]++;
        }
    }
}
