void histogram(long n, const long *data, long nbins, long *hist)
{
    // Zero out the histogram array
    for (long i = 0; i < nbins; i++) {
        hist[i] = 0;
    }

    // Count occurrences
    for (long i = 0; i < n; i++) {
        hist[data[i]] += 1;
    }
}
