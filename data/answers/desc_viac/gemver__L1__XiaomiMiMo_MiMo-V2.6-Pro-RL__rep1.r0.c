/*
 * gemver  --  BLAS-like update of A, x and w.
 *
 * Memory layout: A is a row-major n x n matrix, A(i,j) == A[i*n + j];
 * u1, v1, u2, v2, w, x, y, z are vectors of n elements.
 *
 * Semantics (exactly in this order):
 *   1)  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 *   2)  x[i]    += beta * sum_j A[j][i]*y[j]      (i.e. x += beta * A^T*y)
 *   3)  x[i]    += z[i]
 *   4)  w[i]    += alpha * sum_j A[i][j]*x[j]     (i.e. w += alpha * A*x)
 *
 * No headers are needed (and none besides <math.h> are permitted).
 */

/* Size (in doubles) of the column tile kept in the on-stack accumulator
 * used by step 2.  It only affects locality, never the semantics: for every
 * column i the products A[j][i]*y[j] are still added in increasing j order,
 * then the total is multiplied once by beta and added to x[i], exactly as
 * the specification says.                                                    */
#define ACC_TILE 512

void gemver(long n, double alpha, double beta,
            double *A,
            const double *u1, const double *v1,
            const double *u2, const double *v2,
            double *w, double *x,
            const double *y, const double *z)
{
    const unsigned long m = (unsigned long)n;
    long i, j, i0, len;

    /* ------------------------------------------------------------------
     * 1)  A <- A + u1*v1' + u2*v2'
     * ------------------------------------------------------------------ */
    for (i = 0; i < n; ++i) {
        double *Ai = A + (unsigned long)i * m;
        const double s1 = u1[i];
        const double s2 = u2[i];

        for (j = 0; j < n; ++j) {
            Ai[j] += s1 * v1[j] + s2 * v2[j];
        }
    }

    /* ------------------------------------------------------------------
     * 2)  x <- x + beta * A' * y
     *
     * A is streamed row by row (contiguous, fully prefetchable) while the
     * partial sums for a block of columns live in a small stack array.
     * ------------------------------------------------------------------ */
    for (i0 = 0; i0 < n; i0 += ACC_TILE) {
        double acc[ACC_TILE];

        len = n - i0;
        if (len > ACC_TILE) {
            len = ACC_TILE;
        }

        for (i = 0; i < len; ++i) {
            acc[i] = 0.0;
        }

        for (j = 0; j < n; ++j) {
            const double yj = y[j];
            const double *Aj = A + (unsigned long)j * m + (unsigned long)i0;

            for (i = 0; i < len; ++i) {
                acc[i] += Aj[i] * yj;
            }
        }

        for (i = 0; i < len; ++i) {
            x[i0 + i] += beta * acc[i];
        }
    }

    /* ------------------------------------------------------------------
     * 3)  x <- x + z
     * ------------------------------------------------------------------ */
    for (i = 0; i < n; ++i) {
        x[i] += z[i];
    }

    /* ------------------------------------------------------------------
     * 4)  w <- w + alpha * A * x
     * ------------------------------------------------------------------ */
    for (i = 0; i < n; ++i) {
        const double *Ai = A + (unsigned long)i * m;
        double s = 0.0;

        for (j = 0; j < n; ++j) {
            s += Ai[j] * x[j];
        }
        w[i] += alpha * s;
    }
}
