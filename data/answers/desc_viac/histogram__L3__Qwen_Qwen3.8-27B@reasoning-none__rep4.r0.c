void histogram(long n, const long *data, long nbins, long *hist)
{
    /* Zero out the histogram */
    for (long i = 0; i < nbins; i++) {
        hist[i] = 0;
    }
    
    /* Count occurrences of each value in data */
    for (long i = 0; i < n; i++) {
        long val = data[i];
        hist[val]++;
    }
}
