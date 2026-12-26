#include <math.h>

/*
 * C := alpha * A * A^T + beta * C   (lower triangle of C only, including diagonal)
 *
 * C is n x n, A is n x m, both row-major. Entries of C with column index > row
 * index are left untouched.
 */
void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    long i, j, k;

    for (i = 0; i < n; i++) {
        const double * restrict Ai = A + (size_t)i * (size_t)m;
        double * restrict Ci = C + (size_t)i * (size_t)n;

        for (j = 0; j <= i; j++) {
            const double * restrict Aj = A + (size_t)j * (size_t)m;
            double sum = 0.0;

            /* dot product of row i of A with row j of A */
            for (k = 0; k < m; k++) {
                sum += Ai[k] * Aj[k];
            }

            Ci[j] = alpha * sum + beta * Ci[j];
        }
    }
}
