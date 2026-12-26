#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    for (long i = 0; i < n; i++) {
        const double *Ai = A + i * m;
        double *Ci = C + i * n;
        for (long j = 0; j <= i; j++) {
            const double *Aj = A + j * m;
            double s = 0.0;
            for (long k = 0; k < m; k++) {
                s += Ai[k] * Aj[k];
            }
            Ci[j] = alpha * s + beta * Ci[j];
        }
    }
}
