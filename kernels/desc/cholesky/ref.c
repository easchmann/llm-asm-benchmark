#include <math.h>

long ref_cholesky(long n, double *A)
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
