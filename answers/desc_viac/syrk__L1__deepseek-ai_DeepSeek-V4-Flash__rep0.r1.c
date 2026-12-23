#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A) {
    for (long i = 0; i < n; ++i) {
        double *Ci = C + i * n;
        const double *Ai = A + i * m;
        
        for (long j = 0; j <= i; ++j) {
            const double *Aj = A + j * m;
            double sum = 0.0;
            
            for (long k = 0; k < m; ++k) {
                sum += Ai[k] * Aj[k];
            }
            
            Ci[j] = beta * Ci[j] + alpha * sum;
        }
    }
}
