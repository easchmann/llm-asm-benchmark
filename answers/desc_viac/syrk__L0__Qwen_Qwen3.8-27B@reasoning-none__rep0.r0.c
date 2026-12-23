#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    for (long i = 0; i < n; i++) {
        for (long j = 0; j <= i; j++)
            C[i * n + j] *= beta;
        for (long k = 0; k < m; k++) {
            double aik = A[i * m + k];
            if (aik == 0.0)
                continue;
            double alpha_aik = alpha * aik;
            for (long j = 0; j <= i; j++)
                C[i * n + j] += alpha_aik * A[j * m + k];
        }
    }
}
