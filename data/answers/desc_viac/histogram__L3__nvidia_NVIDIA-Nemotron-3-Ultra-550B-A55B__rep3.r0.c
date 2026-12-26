void histogram(long n, const long *data, long nbins, long *hist) {
    // Initialize all bins to zero
    for (long i = 0; i < nbins; ++i) {
        hist[i] = 0;
    }

    // Count occurrences of each value
    for (long i = 0; i < n; ++i) {
        hist[data[i]]++;
    }
}
