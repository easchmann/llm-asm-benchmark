#include <stdlib.h>

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    /* Mathematically this computes B := alpha * A^T * B, where A is the
       unit lower triangular matrix whose strict lower part is stored in
       A[k*m + i] (element (k, i), k > i).

       The reference computes, for each (i, j):
           B[i*n+j] = alpha * ( B[i*n+j] + sum_{k>i} A[k*m+i] * B[k*n+j] )
       with the k-accumulation happening before the scaling by alpha.

       I keep exactly that order of operations on each element:
         - for each i, for each k > i (ascending k), update row i of B
           across all columns j (this loop over j is contiguous in memory
           and vectorizable),
         - then scale row i by alpha.
       For a fixed (i, j), the sequence of floating-point operations on
       B[i*n+j] is identical to the reference, so the results match
       bit-for-bit (in the absence of FMA contraction), while the
       contiguous inner loop over j gives good performance.

       Processing rows in ascending order is safe because row i only
       reads rows k > i, which have not been overwritten yet (their
       update happens at a later iteration of the i loop). */

    for (long i = 0; i < m; i++) {
        double *restrict Bi = B + (size_t)i * (size_t)n;

        for (long k = i + 1; k < m; k++) {
            const double *restrict Bk = B + (size_t)k * (size_t)n;
            const double a = A[(size_t)k * (size_t)m + (size_t)i];

            for (long j = 0; j < n; j++)
                Bi[j] += a * Bk[j];
        }

        for (long j = 0; j < n; j++)
            Bi[j] = alpha * Bi[j];
    }
}
