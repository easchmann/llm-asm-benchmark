void ref_fft(long n, const double *tw, const double *x, double *y)
{
    long bits = 0;
    while ((1L << bits) < n)
        bits++;
    for (long i = 0; i < n; i++) {
        long r = 0;
        for (long b = 0; b < bits; b++)
            r |= ((i >> b) & 1) << (bits - 1 - b);
        y[2 * r] = x[2 * i];
        y[2 * r + 1] = x[2 * i + 1];
    }
    for (long len = 2; len <= n; len *= 2) {
        long half = len / 2, step = n / len;
        for (long s = 0; s < n; s += len)
            for (long j = 0; j < half; j++) {
                double wr = tw[2 * j * step], wi = tw[2 * j * step + 1];
                double *a = y + 2 * (s + j), *b = y + 2 * (s + j + half);
                double tr = wr * b[0] - wi * b[1], ti = wr * b[1] + wi * b[0];
                b[0] = a[0] - tr;
                b[1] = a[1] - ti;
                a[0] = a[0] + tr;
                a[1] = a[1] + ti;
            }
    }
}
