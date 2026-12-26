#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    long i, j, k;

    for (i = 0; i < n; i++) {
        const double *Ai = A + i * m;
        for (j = 0; j <= i; j++) {
            const double *Aj = A + j * m;
            double dot = 0.0;
            for (k = 0; k < m; k++) {
                dot += Ai[k] * Aj[k];
            }
            C[i * n + j] = beta * C[i * n + j] + alpha * dot;
        }
    }
}
