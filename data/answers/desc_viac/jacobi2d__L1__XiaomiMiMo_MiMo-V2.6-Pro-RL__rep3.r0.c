void jacobi2d(long tsteps, long n, double *A, double *B)
{
    /* A and B never overlap (contract), so restrict helps the compiler
       prove there is no aliasing between reads of one and writes of the
       other and lets it vectorize the inner loops. */
    double * restrict a = A;
    double * restrict b = B;

    const long last = n - 1;          /* loop upper bound for i and j */

    for (long t = 0; t < tsteps; ++t) {

        /* ---- sweep 1: B <- 0.2 * 5-point stencil of A ---- */
        for (long i = 1; i < last; ++i) {
            const double * arow = a + i * n;
            const double * aup  = arow - n;
            const double * adn  = arow + n;
            double       * brow = b + i * n;

            for (long j = 1; j < last; ++j) {
                brow[j] = 0.2 * (arow[j] + arow[j-1] + arow[j+1] + aup[j] + adn[j]);
            }
        }

        /* ---- sweep 2: A <- 0.2 * 5-point stencil of B ---- */
        for (long i = 1; i < last; ++i) {
            const double * brow = b + i * n;
            const double * bup  = brow - n;
            const double * bdn  = brow + n;
            double       * arow = a + i * n;

            for (long j = 1; j < last; ++j) {
                arow[j] = 0.2 * (brow[j] + brow[j-1] + brow[j+1] + bup[j] + bdn[j]);
            }
        }
    }
}
