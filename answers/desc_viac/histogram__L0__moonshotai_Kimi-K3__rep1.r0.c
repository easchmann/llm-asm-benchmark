void histogram(long n, const long *data, long nbins, long *hist)
{
    for (long b = 0; b < nbins; b++)
        hist[b] = 0;

    long i = 0;
    for (; i <= n - 4; i += 4) {
        hist[data[i + 0]]++;
        hist[data[i + 1]]++;
        hist[data[i + 2]]++;
        hist[data[i + 3]]++;
    }
    for (; i < n; i++)
        hist[data[i]]++;
}
