#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A) {
    long i, j, k;

    for (i = 0; i < n; i++) {
        const double *Arow = A + i * m;
        for (j = 0; j <= i; j++) {
            const double *Acol = A + j * m;
            double s = 0.0;
            for (k = 0; k < m; k++) {
                s += Arow[k] * Acol[k];
            }
            double *cptr = C + i * n + j;
            if (beta == 0.0) {
                *cptr = alpha * s;
            } else {
                *cptr = alpha * s + beta * *cptr;
            }
        }
    }
}
