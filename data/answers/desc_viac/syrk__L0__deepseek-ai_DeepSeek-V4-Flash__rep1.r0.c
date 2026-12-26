```c
#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A) {
    const double *A_i;
    double *C_i;
    double *C_j;
    double alpha_Aik;
    long i, j, k;

    for (i = 0; i < n; i++) {
        C_i = C + i * n;
        A_i = A + i * m;

        // Scale lower triangle row i (j <= i) with beta
        for (j = 0; j <= i; j++) {
            C_i[j] *= beta;
        }

        // Accumulate alpha * A[i][k] * A[j][k] for each k, j <= i
        for (k = 0; k < m; k++) {
            alpha_Aik = alpha * A_i[k];
            for (j = 0; j <= i; j++) {
                C_i[j] += alpha_Aik * A[j * m + k];
            }
        }
    }
}
