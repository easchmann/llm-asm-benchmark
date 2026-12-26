void jacobi2d(long tsteps, long n, double *A, double *B)
{
    /* A and B are guaranteed not to overlap; restrict lets the compiler
       optimize the stencil loops without aliasing concerns. */
    double *restrict a = A;
    double *restrict b = B;

    for (long t = 0; t < tsteps; t++) {
        /* A -> B: update interior of B from A and its neighbours. */
        for (long i = 1; i < n - 1; i++) {
            const double *arow  = a + i * n;
            const double *aup   = arow - n;
            const double *adown = arow + n;
            double *brow = b + i * n;
            for (long j = 1; j < n - 1; j++) {
                brow[j] = 0.2 * (arow[j] + arow[j - 1] + arow[j + 1]
                                 + aup[j] + adown[j]);
            }
        }

        /* B -> A: update interior of A from B and its neighbours. */
        for (long i = 1; i < n - 1; i++) {
            double *arow = a + i * n;
            const double *brow  = b + i * n;
            const double *bup   = brow - n;
            const double *bdown = brow + n;
            for (long j = 1; j < n - 1; j++) {
                arow[j] = 0.2 * (brow[j] + brow[j - 1] + brow[j + 1]
                                 + bup[j] + bdown[j]);
            }
        }
    }
}
