#include <stddef.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    long i, j, k;
    long cn = n;   /* C has n columns, row-major */
    long cm = m;   /* A has m columns, row-major */

    for (i = 0; i < n; i++) {
        double *Crow = C + i * cn;

        /* Scale the lower triangle (including diagonal) of row i by beta. */
        for (j = 0; j <= i; j++)
            Crow[j] *= beta;

        /* Accumulate the rank-m update: C[i][j] += alpha * A[i][k] * A[j][k] */
        const double *Ai = A + i * cm;
        for (k = 0; k < m; k++) {
            double aik = Ai[k];
            if (aik == 0.0)
                continue;
            double term = alpha * aik;
            const double *Ak = A + k;  /* A[j][k] = A[j * cm + k] */
            for (j = 0; j <= i; j++)
                Crow[j] += term * Ak[j * cm];
        }
    }
}
