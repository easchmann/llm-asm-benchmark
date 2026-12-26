void jacobi2d(long tsteps, long n, double *A, double *B)
{
    double *restrict a = A;
    double *restrict b = B;

    for (long t = 0; t < tsteps; t++) {
        for (long i = 1; i < n - 1; i++) {
            long row = i * n;
            long up = row - n;
            long dn = row + n;
            for (long j = 1; j < n - 1; j++) {
                b[row + j] = 0.2 * (a[row + j] + a[row + j - 1] + a[row + j + 1]
                                    + a[dn + j] + a[up + j]);
            }
        }
        for (long i = 1; i < n - 1; i++) {
            long row = i * n;
            long up = row - n;
            long dn = row + n;
            for (long j = 1; j < n - 1; j++) {
                a[row + j] = 0.2 * (b[row + j] + b[row + j - 1] + b[row + j + 1]
                                    + b[dn + j] + b[up + j]);
            }
        }
    }
}
