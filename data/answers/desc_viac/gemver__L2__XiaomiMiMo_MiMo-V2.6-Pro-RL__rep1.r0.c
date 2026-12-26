/*
 * gemver  (vector/matrix update kernel)
 *
 *   1)  A = A + u1 * v1^T + u2 * v2^T
 *   2)  x = x + beta * A^T * y + z
 *   3)  w = w + alpha * A * x
 *
 * A is an n x n matrix stored row-major: element (i, j) is at A[i*n + j].
 * u1, v1, u2, v2, w, x, y, z are vectors of length n.
 * A, x and w are read and written; all other arguments are read-only.
 * The arrays do not overlap.  n >= 1.
 */

void gemver(long n, double alpha, double beta, double *A,
            const double *u1, const double *v1,
            const double *u2, const double *v2,
            double *w, double *x,
            const double *y, const double *z);

void gemver(long n, double alpha, double beta, double *A,
            const double *u1, const double *v1,
            const double *u2, const double *v2,
            double *w, double *x,
            const double *y, const double *z)
{
    const long N = n;

    /*
     * Steps 1 and 2, fused over the rows of A.
     *
     * Row j of A is first brought completely up to date
     *     A[j*n + i] = A[j*n + i] + u1[j]*v1[i] + u2[j]*v2[i],
     * and that finished row is then immediately used for the
     * rank-1 accumulation into x:
     *     x[i] += beta * A[j*n + i] * y[j].
     *
     * Both rows of A and vectors are traversed in increasing j, and every
     * element of A is augmented only with the data of its own row, so the
     * values of A, x produced here are exactly those of the two steps
     * executed back to back.  Fusing the loops keeps each A row cache-resident
     * instead of streaming the whole matrix twice.
     */
    for (long j = 0; j < N; ++j) {
        double *Aj = A + j * N;
        const double a1 = u1[j];
        const double a2 = u2[j];

        for (long i = 0; i < N; ++i) {
            /* left-to-right evaluation matches  A + u1*v1^T + u2*v2^T  */
            Aj[i] = Aj[i] + a1 * v1[i] + a2 * v2[i];
        }

        {
            const double t = beta * y[j];
            for (long i = 0; i < N; ++i) {
                x[i] += t * Aj[i];   /* x += beta * A^T y, term by term in j */
            }
        }
    }

    /* x = x + z */
    for (long i = 0; i < N; ++i) {
        x[i] += z[i];
    }

    /*
     * Step 3: w = w + alpha * A * x, i.e.
     *     w[i] += alpha * sum_j A[i*n + j] * x[j].
     * Rows of A are read contiguously; x has been fully updated above.
     */
    for (long i = 0; i < N; ++i) {
        const double *Ai = A + i * N;
        double s = 0.0;

        for (long j = 0; j < N; ++j) {
            s += Ai[j] * x[j];
        }

        w[i] += alpha * s;
    }
}
