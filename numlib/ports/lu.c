/* LU factorisation with partial pivoting P A = L U of an n x n matrix, row-major, in place, as
 * LAPACK dgetrf: in column k the pivot is the first row p >= k with the largest |A[p][k]|; rows k
 * and p are swapped over their full length and ipiv[k] = p (0-based).  On return the strictly lower
 * triangle of A holds L (unit diagonal, not stored) and the upper triangle holds U.  Returns 0, or
 * k + 1 for the first column k whose pivot is exactly zero; the factorisation then continues as in
 * dgetrf (no swap and no division in that column).  Unblocked right-looking order of LAPACK dgetf2. */
#include <math.h>

long lu(long n, double *A, long *ipiv)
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
