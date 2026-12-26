/*
 * gemver -- vector/matrix update:
 *
 *     (1)  A = A + u1 * v1^T + u2 * v2^T
 *     (2)  x = x + beta * A^T * y + z
 *     (3)  w = w + alpha * A * x
 *
 * A is n x n stored row-major: element (i, j) is at A[i*n + j].
 * All vectors have n elements.  The three steps are carried out in the order
 * above and each one uses the values produced by the previous ones.
 * The caller guarantees that no two arrays overlap (hence "restrict").
 */

void gemver(long n, double alpha, double beta,
            double * restrict A,
            const double * restrict u1, const double * restrict v1,
            const double * restrict u2, const double * restrict v2,
            double * restrict w, double * restrict x,
            const double * restrict y, const double * restrict z)
{
    long i;
    long j;

    /* Step 1: A = A + u1 * v1^T + u2 * v2^T.
       Rows of A are streamed, so all accesses are sequential. */
    for (i = 0; i < n; ++i) {
        double * Ai = A + i * n;
        const double u1i = u1[i];
        const double u2i = u2[i];

        for (j = 0; j < n; ++j) {
            Ai[j] = (Ai[j] + u1i * v1[j]) + u2i * v2[j];
        }
    }

    /* Step 2: x = x + beta * A^T * y + z.
       A^T * y is accumulated row by row, so each entry x[j] receives the
       products A(i,j)*y(i) in increasing order of i (the order of the
       definition), while A is still read sequentially.  The vector z is
       added after the matrix-vector product. */
    for (i = 0; i < n; ++i) {
        const double * Ai = A + i * n;
        const double beta_yi = beta * y[i];

        for (j = 0; j < n; ++j) {
            x[j] += Ai[j] * beta_yi;
        }
    }
    for (j = 0; j < n; ++j) {
        x[j] += z[j];
    }

    /* Step 3: w = w + alpha * A * x.
       Row-wise dot products with x; each row is read sequentially. */
    for (i = 0; i < n; ++i) {
        const double * Ai = A + i * n;
        double wi = w[i];

        for (j = 0; j < n; ++j) {
            wi += alpha * Ai[j] * x[j];
        }
        w[i] = wi;
    }
}
