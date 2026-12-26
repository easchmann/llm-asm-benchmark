void jacobi2d(long tsteps, long n, double *A, double *B)
{
    const long last = n - 1; /* interior indices run 1 .. n-2, i.e. < last */
    long t;

    for (t = 0; t < tsteps; ++t) {
        long i;

        /* Sweep 1: B <- 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j]) */
        for (i = 1; i < last; ++i) {
            double *restrict brow = B + i * n;
            const double *restrict acur = A + i * n;
            const double *restrict aup = A + (i - 1) * n;
            const double *restrict adn = A + (i + 1) * n;
            long j;

            for (j = 1; j < last; ++j) {
                brow[j] = 0.2 * (acur[j] + acur[j - 1] + acur[j + 1] + aup[j] + adn[j]);
            }
        }

        /* Sweep 2: A <- 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j]) */
        for (i = 1; i < last; ++i) {
            double *restrict arow = A + i * n;
            const double *restrict bcur = B + i * n;
            const double *restrict bup = B + (i - 1) * n;
            const double *restrict bdn = B + (i + 1) * n;
            long j;

            for (j = 1; j < last; ++j) {
                arow[j] = 0.2 * (bcur[j] + bcur[j - 1] + bcur[j + 1] + bup[j] + bdn[j]);
            }
        }
    }
}
