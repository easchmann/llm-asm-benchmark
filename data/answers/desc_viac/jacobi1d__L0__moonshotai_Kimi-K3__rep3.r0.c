void jacobi1d(long tsteps, long n, double *A, double *B)
{
    /* A and B are guaranteed not to overlap; expose that fact via
       restrict-qualified local pointers so GCC can vectorize the loops. */
    double *restrict a = A;
    double *restrict b = B;

    for (long t = 0; t < tsteps; t++) {
        for (long i = 1; i < n - 1; i++)
            b[i] = (a[i - 1] + a[i] + a[i + 1]) / 3.0;
        for (long i = 1; i < n - 1; i++)
            a[i] = (b[i - 1] + b[i] + b[i + 1]) / 3.0;
    }
}
