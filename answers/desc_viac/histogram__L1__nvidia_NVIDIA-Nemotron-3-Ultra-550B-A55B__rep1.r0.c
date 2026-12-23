void histogram(long n, const long *data, long nbins, long *hist) {
    /* Initialize histogram bins to zero */
    for (long i = 0; i < nbins; ++i) {
        hist[i] = 0;
    }

    /* Accumulate counts */
    for (long i = 0; i < n; ++i) {
        long bin = data[i];
        hist[bin] += 1;
    }
}
