#include <stddef.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* Step 1: A += u1 * v1^T + u2 * v2^T */
    for (i = 0; i < n; i++) {
        double ui1 = u1[i];
        double ui2 = u2[i];
        double *Ai = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            Ai[j] += ui1 * v1[j] + ui2 * v2[j];
        }
    }

    /* Step 2: x += beta * A^T * y
       Computed as: for each row j of A, scale row by beta*y[j] and
       accumulate element-wise into x. This keeps the inner loop
       contiguous in memory (row-major A). */
    for (j = 0; j < n; j++) {
        double tyj = beta * y[j];
        const double *Aj = A + (size_t)j * (size_t)n;
        if (tyj != 0.0) {
            for (i = 0; i < n; i++) {
                x[i] += tyj * Aj[i];
            }
        }
    }

    /* Step 3: x += z */
    for (i = 0; i < n; i++) {
        x[i] += z[i];
    }

    /* Step 4: w += alpha * A * x, using the updated x */
    for (i = 0; i < n; i++) {
        double s = 0.0;
        const double *Ai = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            s += Ai[j] * x[j];
        }
        w[i] += alpha * s;
    }
}
