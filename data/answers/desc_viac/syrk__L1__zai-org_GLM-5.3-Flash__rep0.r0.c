#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    long i, j, k;

    for (i = 0; i < n; i++) {
        const double *Ai = A + i * m;

        /* Handle j == i separately (diagonal). */
        if (alpha == 0.0) {
            C[i * n + i] = beta * C[i * n + i];
        } else {
            double s = 0.0;
            for (k = 0; k < m; k++) {
                s += Ai[k] * Ai[k];
            }
            C[i * n + i] = beta * C[i * n + i] + alpha * s;
        }

        for (j = 0; j < i; j++) {
            const double *Aj = A + j * m;
            if (alpha == 0.0) {
                C[i * n + j] = beta * C[i * n + j];
            } else {
                double s = 0.0;
                for (k = 0; k < m; k++) {
                    s += Ai[k] * Aj[k];
                }
                C[i * n + j] = beta * C[i * n + j] + alpha * s;
            }
        }
    }
}
