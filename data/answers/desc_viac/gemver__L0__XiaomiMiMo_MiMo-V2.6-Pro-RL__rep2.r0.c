/*
 * gemver
 *
 *   A := A + u1*v1' + u2*v2'
 *   x := x + beta*A'*y
 *   x := x + z
 *   w := w + alpha*A*x
 *
 * A is row major: element (i,j) is A[i*n + j].
 *
 * Only the traversal order of independent loops is changed (so that A is
 * always streamed densely and the compiler can auto-vectorise); every
 * floating point operation is still performed in the very order used by
 * the formulation above, so the results are built from identical
 * sequences of additions and multiplications.
 */

void gemver(long n, double alpha, double beta,
            double * restrict A,
            const double * restrict u1,
            const double * restrict v1,
            const double * restrict u2,
            const double * restrict v2,
            double * restrict w,
            double * restrict x,
            const double * restrict y,
            const double * restrict z)
{
    long i, j;

    /* 1) A += u1*v1' + u2*v2' : one dense row at a time.  Each element is
     * updated as ((A + u1*v1) + u2*v2), exactly as specified.            */
    for (i = 0; i < n; ++i) {
        double * const Ai = A + i * n;
        const double a1 = u1[i];
        const double a2 = u2[i];

        for (j = 0; j < n; ++j) {
            Ai[j] = Ai[j] + a1 * v1[j] + a2 * v2[j];
        }
    }

    /* 2) x += beta*A'*y.  The two loops are interchanged so that A is
     * streamed row-wise instead of by columns.  For a fixed i the terms
     * are still added with j increasing, so every x[i] is accumulated
     * from the identical sequence of additions.                          */
    for (j = 0; j < n; ++j) {
        const double * const Aj = A + j * n;
        const double yj = y[j];

        for (i = 0; i < n; ++i) {
            x[i] = x[i] + beta * Aj[i] * yj;
        }
    }

    /* 3) x += z */
    for (i = 0; i < n; ++i) {
        x[i] = x[i] + z[i];
    }

    /* 4) w += alpha*A*x.  Unrolled for instruction level parallelism, but
     * the additions feeding each w[i] remain strictly sequential, so each
     * sum is built exactly as specified.                                 */
    for (i = 0; i < n; ++i) {
        const double * const Ai = A + i * n;
        double s = w[i];
        long k;

        for (k = 0; k + 4 <= n; k += 4) {
            s = s + alpha * Ai[k] * x[k];
            s = s + alpha * Ai[k + 1] * x[k + 1];
            s = s + alpha * Ai[k + 2] * x[k + 2];
            s = s + alpha * Ai[k + 3] * x[k + 3];
        }
        for (; k < n; ++k) {
            s = s + alpha * Ai[k] * x[k];
        }

        w[i] = s;
    }
}
