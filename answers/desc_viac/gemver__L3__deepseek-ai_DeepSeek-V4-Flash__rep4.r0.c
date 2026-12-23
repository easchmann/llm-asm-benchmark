```c
#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z) {
    // Update A with outer products: A = A + u1*v1^T + u2*v2^T
    for (long i = 0; i < n; i++) {
        for (long j = 0; j < n; j++) {
            A[i*n + j] += u1[i] * v1[j] + u2[i] * v2[j];
        }
    }

    // Compute temporary vector t = A^T * y
    double *t = (double*)malloc(n * sizeof(double));
    if (!t) return; // handle allocation failure (though size is usually small)
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += A[j*n + i] * y[j]; // A^T element (i,j) = A[j][i]
        }
        t[i] = sum;
    }

    // Update x: x = x + beta * t + z
    for (long i = 0; i < n; i++) {
        x[i] += beta * t[i] + z[i];
    }
    free(t);

    // Compute temporary vector s = A * x_new
    double *s = (double*)malloc(n * sizeof(double));
    if (!s) return;
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += A[i*n + j] * x[j];
        }
        s[i] = sum;
    }

    // Update w: w = w + alpha * s
    for (long i = 0; i < n; i++) {
        w[i] += alpha * s[i];
    }
    free(s);
}
