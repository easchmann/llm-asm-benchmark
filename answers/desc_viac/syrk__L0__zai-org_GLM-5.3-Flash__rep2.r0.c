#include <stddef.h>

/*
    void syrk(long n, long m, double alpha, double beta, double *C, const double *A)

    Computes (lower triangle only, j <= i, row-major):

        C[i][j] = beta  * C[i][j] + alpha * sum_k A[i][k] * A[j][k]

    i.e. a symmetric rank-m update of the lower triangle of C, where C is
    n x n and A is n x m.

    Implementation notes:
      - The scaling by beta is applied first, row by row (contiguous writes,
        vectorizable by the compiler).
      - The update is organized so the innermost loop runs over k, reading
        both A row i and A row j contiguously (a dot product). Row i stays
        hot in cache while the dot products against rows j = 0..i are taken.
      - Only entries with j <= i are ever written; the upper triangle of C
        is left completely untouched.
      - Indices are promoted to size_t before multiplication to avoid any
        intermediate overflow concerns, though long is 64-bit on the target.
*/
void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    const size_t un = (size_t)n;
    const size_t um = (size_t)m;

    for (long i = 0; i < n; i++) {
        double       *Crow = C + (size_t)i * un;
        const double *Ai   = A + (size_t)i * um;

        /* Scale the first i+1 entries of row i of C by beta. */
        for (long j = 0; j <= i; j++)
            Crow[j] *= beta;

        /* Rank-m update for row i: for each j <= i, the dot product of
           A row i with A row j, scaled by alpha, added into C[i][j]. */
        for (long j = 0; j <= i; j++) {
            const double *Aj = A + (size_t)j * um;
            double s = 0.0;
            for (long k = 0; k < m; k++)
                s += Ai[k] * Aj[k];
            Crow[j] += alpha * s;
        }
    }
}
