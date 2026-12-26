/*
 * gesummv
 *
 * Computes, for i = 0 .. n-1:
 *
 *     tmp[i] = sum_j A[i][j] * x[j]
 *     y[i]   = alpha * tmp[i] + beta * sum_j B[i][j] * x[j]
 *
 * A and B are n x n matrices in row-major order (element (i,j) at i*n + j).
 * tmp is scratch space (its final contents are irrelevant), y is output only.
 * The two sums for row i are accumulated in the natural order j = 0 .. n-1,
 * so the floating-point evaluation order matches the reference loop nest.
 */

void gesummv(long n, double alpha, double beta,
             const double *A, const double *B,
             double *tmp, const double *x, double *y)
{
    const double *Ai = A;      /* row i of A */
    const double *Bi = B;      /* row i of B */
    double *ti = tmp;
    double *yi = y;
    long i;

    for (i = 0; i < n; ++i) {
        double sA = 0.0;
        double sB = 0.0;
        const double *ai = Ai;
        const double *bi = Bi;
        const double *xp = x;
        long j;

        for (j = 0; j < n; ++j) {
            double xj = *xp++;
            sA = *ai++ * xj + sA;
            sB = *bi++ * xj + sB;
        }

        *ti++ = sA;
        *yi++ = alpha * sA + beta * sB;

        Ai += n;
        Bi += n;
    }
}
