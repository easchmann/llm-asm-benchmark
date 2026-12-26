#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    for (long i = 0; i < n; i++) {
        double *Crow = C + (long)((size_t)i * (size_t)n);
        const double *Ai = A + (long)((size_t)i * (size_t)m);

        /* Scale the updated (lower-triangular) part of row i by beta. */
        for (long j = 0; j <= i; j++)
            Crow[j] *= beta;

        /* Accumulate alpha * A[i,:]' * A[:j] into the lower triangle. */
        for (long k = 0; k < m; k++) {
            double a = alpha * Ai[k];
            const double *Aj = A;
            for (long j = 0; j <= i; j++) {
                Crow[j] += a * Aj[k];
                Aj += m;
            }
        }
    }
}
