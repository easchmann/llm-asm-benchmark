/* gesummv: y = alpha * (A * x) + beta * (B * x)
 *
 * A and B are n x n in row-major order (element (i,j) at i*n + j).
 * tmp is scratch space (final contents do not matter), x is input,
 * y is output only.  No two arrays overlap.
 */

void gesummv(long n, double alpha, double beta,
             const double *A, const double *B,
             double *tmp, const double *x, double *y)
{
    /* The arrays are known not to overlap, so let the compiler know that
       via restrict-qualified local pointers (the function signature is
       kept exactly as specified). */
    const double * restrict A_p = A;
    const double * restrict B_p = B;
    const double * restrict x_p = x;
    double * restrict tmp_p = tmp;
    double * restrict y_p = y;

    for (long i = 0; i < n; ++i) {
        const double * const Ai = A_p + i * n;
        const double * const Bi = B_p + i * n;

        /* Both dot products accumulate in ascending order of j, exactly
           as the two sequential sums in the specification. */
        double accA = 0.0;
        double accB = 0.0;

        for (long j = 0; j < n; ++j) {
            const double xj = x_p[j];
            accA += Ai[j] * xj;
            accB += Bi[j] * xj;
        }

        tmp_p[i] = accA;
        y_p[i] = alpha * accA + beta * accB;
    }
}
