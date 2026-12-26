void gesummv(long n, double alpha, double beta,
             const double *A, const double *B,
             double *tmp, const double *x, double *y)
{
    /*
     * Local copies with restrict: the problem states that no two arrays
     * overlap, so this tells the compiler it may assume there is no aliasing
     * between the matrix rows, the input vector x and the output data.
     */
    const double * restrict a = A;
    const double * restrict b = B;
    const double * restrict v = x;
    double * restrict t = tmp;
    double * restrict r = y;

    for (long i = 0; i < n; i++) {
        const double *rowa = a + i * n;
        const double *rowb = b + i * n;

        double sa = 0.0;   /* accumulator for A[i][*] * x  */
        double sb = 0.0;   /* accumulator for B[i][*] * x  */

        for (long j = 0; j < n; j++) {
            const double xj = v[j];
            sa += rowa[j] * xj;
            sb += rowb[j] * xj;
        }

        t[i] = sa;
        r[i] = alpha * sa + beta * sb;
    }
}
