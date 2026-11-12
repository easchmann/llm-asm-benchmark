/* Cholesky factorisation A = L L^T of a symmetric positive definite n x n matrix, row-major, lower
 * triangle, as LAPACK dpotrf with uplo 'L': on return the lower triangle of A (diagonal included)
 * holds L; the strictly upper triangle is neither read nor written.  Returns 0, or k + 1 if the
 * leading minor of order k + 1 is not positive definite (A is then partly overwritten).
 * Unblocked left-looking order of LAPACK dpotf2. */
#include <math.h>

long cholesky(long n, double *A)
{
    for (long j = 0; j < n; j++) {
        double d = A[j * n + j];
        for (long k = 0; k < j; k++)
            d -= A[j * n + k] * A[j * n + k];
        if (!(d > 0.0))
            return j + 1;
        d = sqrt(d);
        A[j * n + j] = d;
        for (long i = j + 1; i < n; i++) {
            double s = A[i * n + j];
            for (long k = 0; k < j; k++)
                s -= A[i * n + k] * A[j * n + k];
            A[i * n + j] = s / d;
        }
    }
    return 0;
}
