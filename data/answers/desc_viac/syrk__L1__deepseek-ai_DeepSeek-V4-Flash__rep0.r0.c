```c
#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A) {
    for (long i = 0; i < n; ++i) {
        // pointer to row i of C and row i of A
        double *Ci = C + i * n;
        const double *Ai = A + i * m;
        
        for (long j = 0; j <= i; ++j) {
            const double *Aj = A + j * m;  // row j of A
            double sum = 0.0;
            
            // compute dot product of A[i][*] and A[j][*]
            for (long k = 0; k < m; ++k) {
                sum += Ai[k] * Aj[k];
            }
            
            Ci[j] = beta * Ci[j] + alpha * sum;
        }
    }
}
