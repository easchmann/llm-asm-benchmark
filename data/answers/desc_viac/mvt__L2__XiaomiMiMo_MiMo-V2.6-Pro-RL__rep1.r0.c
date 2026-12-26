/* mvt: x1 = x1 + A*y_1 , x2 = x2 + A^T*y_2
 *
 * A is n x n, stored row-major: A[i*n + j].
 * Element (i, j) of A contributes
 *     x1[i] += A[i*n + j] * y_1[j]
 *     x2[j] += A[i*n + j] * y_2[i]
 *
 * Both updates are performed in an order that streams the rows of A
 * sequentially (unit stride), while keeping the per-element update order
 * (i increasing for x2, j increasing for x1) identical to a naive
 * reference implementation, so results are bitwise reproducible.
 */

void mvt(long n, double *x1, double *x2,
         const double *y_1, const double *y_2, const double *A)
{
    long i, j;

    /* ---- x1 = x1 + A * y_1 ------------------------------------- */
    for (i = 0; i < n; ++i) {
        const double *__restrict row = A + i * n;
        double acc = x1[i];

        for (j = 0; j < n; ++j) {
            acc += row[j] * y_1[j];
        }

        x1[i] = acc;
    }

    /* ---- x2 = x2 + A^T * y_2 ----------------------------------- */
    /* x2[j] += sum_i A[i*n + j] * y_2[i]; accumulate row by row so
       that A is read with unit stride. */
    for (i = 0; i < n; ++i) {
        const double *__restrict row = A + i * n;
        double *__restrict x2p = x2;
        double t = y_2[i];

        for (j = 0; j < n; ++j) {
            x2p[j] += row[j] * t;
        }
    }
}
