void histogram(long n, const long *data, long nbins, long *hist)
{
    const long *restrict d = data;
    long *restrict h = hist;

    long i = 0;
    long j = 0;

    while (nbins - j >= 8) {
        h[j + 0] = 0;
        h[j + 1] = 0;
        h[j + 2] = 0;
        h[j + 3] = 0;
        h[j + 4] = 0;
        h[j + 5] = 0;
        h[j + 6] = 0;
        h[j + 7] = 0;
        j += 8;
    }

    while (j < nbins) {
        h[j] = 0;
        ++j;
    }

    while (n - i >= 8) {
        long a = d[i + 0];
        long b = d[i + 1];
        long c = d[i + 2];
        long e = d[i + 3];
        long f = d[i + 4];
        long g = d[i + 5];
        long k = d[i + 6];
        long m = d[i + 7];

        h[a] += 1;
        h[b] += 1;
        h[c] += 1;
        h[e] += 1;
        h[f] += 1;
        h[g] += 1;
        h[k] += 1;
        h[m] += 1;

        i += 8;
    }

    while (i < n) {
        h[d[i]] += 1;
        ++i;
    }
}
