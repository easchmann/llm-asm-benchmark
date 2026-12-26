#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    long i, j, k;

    for (i = 0; i < n; i++) {
        double *Ci = C + i * n;
        const double *Ai = A + i * m;

        /* Scale the lower-triangular part of row i, including diagonal */
        for (j = 0; j <= i; j++)
            Ci[j] *= beta;

        /* Accumulate alpha * (row_i of A) . (row_j of A) into C[i][j] */
        if (alpha != 0.0) {
            for (j = 0; j <= i; j++) {
                double s = 0.0;
                const double *Aj = A + j * m;

                for (k = 0; k < m; k++)
                    s += Ai[k] * Aj[k];

                Ci[j] += alpha * s;
            }
        }
    }
}
