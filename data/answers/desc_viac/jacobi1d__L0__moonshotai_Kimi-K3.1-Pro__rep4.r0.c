void jacobi1d(long tsteps, long n, double *A, double *B)
{
    double *restrict a = A;
    double *restrict b = B;
    const long end = n - 1;

    for (long t = 0; t < tsteps; ++t) {
        for (long i = 1; i < end; ++i)
            b[i] = (a[i - 1] + a[i] + a[i + 1]) / 3.0;

        for (long i = 1; i < end; ++i)
            a[i] = (b[i - 1] + b[i] + b[i + 1]) / 3.0;
    }
}
