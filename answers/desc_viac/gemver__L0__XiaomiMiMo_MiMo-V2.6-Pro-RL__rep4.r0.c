/*
 * gemver –  BLAS-style kernel
 *
 *   A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]        (rank-2 update of A)
 *   x[i]    += beta * sum_j A[j][i]*y[j]        (x += beta*A^T*y)
 *   x[i]    += z[i]                             (x += z)
 *   w[i]    += alpha * sum_j A[i][j]*x[j]       (w += alpha*A*x)
 *
 * A is row-major (A[i*n + j]).  All arrays are disjoint.
 *
 * The code is tiled so that every element is streamed from memory only a
 * constant number of times; within a tile all accesses are sequential.
 * The floating point operations of each individual loop are performed in
 * exactly the order of the reference loops, so the results are bit-for-bit
 * identical to the naive implementations.
 */

void gemver(long n, double alpha, double beta, double *A,
            const double *u1, const double *v1,
            const double *u2, const double *v2,
            double *w, double *x,
            const double *y, const double *z)
{
    /* local restricted aliases help gcc's auto-vectorizer (arguments
       are guaranteed disjoint) */
    double       * restrict Ar = A;
    const double * restrict U1 = u1;
    const double * restrict V1 = v1;
    const double * restrict U2 = u2;
    const double * restrict V2 = v2;
    double       * restrict W  = w;
    double       * restrict X  = x;
    const double * restrict Y  = y;
    const double * restrict Z  = z;

    enum { ROWS = 32, COLS = 256 };   /* tile sizes */

    long i, j, i0, i1, j0, j1;

    /* ------------------------------------------------------------------
     * 1)  A = A + u1*v1' + u2*v2'
     * ------------------------------------------------------------------ */
    for (i0 = 0; i0 < n; i0 += ROWS) {
        i1 = i0 + ROWS;  if (i1 > n) i1 = n;
        for (j0 = 0; j0 < n; j0 += COLS) {
            j1 = j0 + COLS;  if (j1 > n) j1 = n;
            for (i = i0; i < i1; ++i) {
                double *Ai = Ar + i * n;
                const double a1 = U1[i];
                const double a2 = U2[i];
                for (j = j0; j < j1; ++j) {
                    double t = Ai[j];
                    t = t + a1 * V1[j];
                    t = t + a2 * V2[j];
                    Ai[j] = t;
                }
            }
        }
    }

    /* ------------------------------------------------------------------
     * 2)  x = x + beta * A^T * y
     *     rows of A are walked sequentially (j outer, i inner); for every
     *     fixed i the products are added to x[i] in increasing j order,
     *     just like the reference loop.
     * ------------------------------------------------------------------ */
    for (i0 = 0; i0 < n; i0 += ROWS) {
        i1 = i0 + ROWS;  if (i1 > n) i1 = n;
        for (j0 = 0; j0 < n; j0 += COLS) {
            j1 = j0 + COLS;  if (j1 > n) j1 = n;
            for (j = j0; j < j1; ++j) {
                const double *Aj = Ar + j * n;
                const double yj  = Y[j];
                for (i = i0; i < i1; ++i) {
                    const double t = beta * Aj[i];
                    X[i] = X[i] + t * yj;
                }
            }
        }
    }

    /* ------------------------------------------------------------------
     * 3)  x = x + z
     * ------------------------------------------------------------------ */
    for (i = 0; i < n; ++i) {
        X[i] = X[i] + Z[i];
    }

    /* ------------------------------------------------------------------
     * 4)  w = w + alpha * A * x
     *     rows of A and of x are walked sequentially; w[i] accumulates its
     *     products in increasing j order.
     * ------------------------------------------------------------------ */
    for (i0 = 0; i0 < n; i0 += ROWS) {
        i1 = i0 + ROWS;  if (i1 > n) i1 = n;
        for (j0 = 0; j0 < n; j0 += COLS) {
            j1 = j0 + COLS;  if (j1 > n) j1 = n;
            for (i = i0; i < i1; ++i) {
                double *Ai = Ar + i * n;
                double wi  = W[i];
                for (j = j0; j < j1; ++j) {
                    const double t = alpha * Ai[j];
                    wi = wi + t * X[j];
                }
                W[i] = wi;
            }
        }
    }
}
