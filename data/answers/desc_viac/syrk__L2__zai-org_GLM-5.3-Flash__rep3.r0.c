#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    if (n <= 0 || m <= 0)
        return;

    for (long i = 0; i < n; i++) {
        const double *Ai = A + (size_t)i * (size_t)m;
        double *Ci = C + (size_t)i * (size_t)n;

        for (long j = 0; j <= i; j++) {
            const double *Aj = A + (size_t)j * (size_t)m;

            double sum = 0.0;
            for (long k = 0; k < m; k++) {
                sum += Ai[k] * Aj[k];
            }

            Ci[j] = alpha * sum + beta * Ci[j];
        }
    }
}
