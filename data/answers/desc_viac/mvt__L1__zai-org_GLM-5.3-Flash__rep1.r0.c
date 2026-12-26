#include <math.h>

/* mvt: x1 += A * y_1   and   x2 += A^T * y_2
 * A is n x n row-major, x1, x2, y_1, y_2 have n elements.
 * x1 and x2 are updated in place (their initial values are added to).
 */
void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    long i, j;

    /* x1[i] += sum_j A[i][j] * y_1[j]
     * Row-major access: walk A row i sequentially, good locality.
     */
    for (i = 0; i < n; i++) {
        const double *row = A + (long)i * n;
        double sum = x1[i];
        for (j = 0; j < n; j++) {
            sum += row[j] * y_1[j];
        }
        x1[i] = sum;
    }

    /* x2[i] += sum_j A[j][i] * y_2[j]
     * Instead of walking A column-wise (bad locality), swap the loops:
     * for each row j of A, scatter A[j][i] * y_2[j] into x2[i].
     * A is still accessed row-major (sequential), and x2 fits in cache.
     */
    for (j = 0; j < n; j++) {
        const double *row = A + (long)j * n;
        const double yj = y_2[j];
        if (yj != 0.0) {
            for (i = 0; i < n; i++) {
                x2[i] += row[i] * yj;
            }
        }
    }
}
