#include <math.h>

void trmv(long n, const double *L, const double *x, double *y) {
    // Since L is lower triangular, for each row i we compute sum_{j=0..i} L[i*n+j] * x[j]
    // We store the result in y[i]
    
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        long base = i * n;
        for (long j = 0; j <= i; j++) {
            sum += L[base + j] * x[j];
        }
        y[i] = sum;
    }
}
