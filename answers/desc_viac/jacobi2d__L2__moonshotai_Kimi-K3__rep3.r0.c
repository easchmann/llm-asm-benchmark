void jacobi2d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; t++) {
        for (long i = 1; i < n - 1; i++) {
            const double *a0  = A + i * n;
            const double *aup = A + (i - 1) * n;
            const double *adn = A + (i + 1) * n;
            double *brow = B + i * n;
            for (long j = 1; j < n - 1; j++) {
                brow[j] = 0.2 * (a0[j] + a0[j - 1] + a0[j + 1]
                                 + adn[j] + aup[j]);
            }
        }
        for (long i = 1; i < n - 1; i++) {
            const double *b0  = B + i * n;
            const double *bup = B + (i - 1) * n;
            const double *bdn = B + (i + 1) * n;
            double *arow = A + i * n;
            for (long j = 1; j < n - 1; j++) {
                arow[j] = 0.2 * (b0[j] + b0[j - 1] + b0[j + 1]
                                 + bdn[j] + bup[j]);
            }
        }
    }
}
