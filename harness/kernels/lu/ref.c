#include <math.h>

long ref_lu(long n, double *A, long *ipiv)
{
    long info = 0;
    for (long k = 0; k < n; k++) {
        long p = k;
        for (long i = k + 1; i < n; i++)
            if (fabs(A[i * n + k]) > fabs(A[p * n + k]))
                p = i;
        ipiv[k] = p;
        if (A[p * n + k] != 0.0) {
            if (p != k)
                for (long j = 0; j < n; j++) {
                    double t = A[k * n + j];
                    A[k * n + j] = A[p * n + j];
                    A[p * n + j] = t;
                }
            for (long i = k + 1; i < n; i++)
                A[i * n + k] /= A[k * n + k];
        } else if (!info)
            info = k + 1;
        for (long i = k + 1; i < n; i++)
            for (long j = k + 1; j < n; j++)
                A[i * n + j] -= A[i * n + k] * A[k * n + j];
    }
    return info;
}
