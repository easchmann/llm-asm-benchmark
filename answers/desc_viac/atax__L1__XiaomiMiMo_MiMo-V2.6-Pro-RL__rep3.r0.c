/*
 * atax :  y = A^T (A x)
 *
 *   A   : m x n matrix, row-major -- element (i, j) is A[i*n + j]
 *   x   : n elements
 *   y   : n elements, output only (initial contents are undefined)
 *   tmp : m elements, scratch space
 *
 * Computed as the two matrix-vector products
 *
 *      tmp = A * x       (m-vector,  tmp[i] = sum_j A[i][j] * x[j])
 *      y   = A^T * tmp   (n-vector,  y[j]   = sum_i A[i][j] * tmp[i])
 *
 * Rows are processed in blocks of BI rows and the columns in strips of BJ,
 * which keeps the corresponding pieces of x and y resident in the first
 * level cache while the rows of the block are streamed through.  The order
 * in which the rows contribute to every y[j] is the natural one (row 0
 * first, ..., row m-1 last), exactly as in the reference computation.
 */

static void atax_impl(long m, long n,
                      const double *__restrict A,
                      const double *__restrict x,
                      double *__restrict y,
                      double *__restrict tmp)
{
    enum { BI = 32, BJ = 64 };        /* row block and column strip */

    long i, j, i0, i1, j0, j1, k, len;

    /* y = 0 */
    for (j = 0; j < n; ++j) {
        y[j] = 0.0;
    }

    for (i0 = 0; i0 < m; i0 += BI) {
        i1 = i0 + BI;
        if (i1 > m) {
            i1 = m;
        }

        for (i = i0; i < i1; ++i) {
            tmp[i] = 0.0;
        }

        /* ---- tmp = A * x --------------------------------------------- */

        for (j0 = 0; j0 < n; j0 += BJ) {
            j1 = j0 + BJ;
            if (j1 > n) {
                j1 = n;
            }
            len = j1 - j0;

            for (i = i0; i < i1; ++i) {
                const double *__restrict row = A + i * n + j0;
                const double *__restrict xp  = x + j0;
                double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;

                /* several independent accumulators: no serial chain */
                for (k = 0; k + 4 <= len; k += 4) {
                    s0 += row[k]     * xp[k];
                    s1 += row[k + 1] * xp[k + 1];
                    s2 += row[k + 2] * xp[k + 2];
                    s3 += row[k + 3] * xp[k + 3];
                }
                for (; k < len; ++k) {
                    s0 += row[k] * xp[k];
                }

                tmp[i] += (s0 + s1) + (s2 + s3);
            }
        }

        /* ---- y += A^T * tmp  (rows of the current block) -------------- */

        for (j0 = 0; j0 < n; j0 += BJ) {
            j1 = j0 + BJ;
            if (j1 > n) {
                j1 = n;
            }
            len = j1 - j0;

            for (i = i0; i < i1; ++i) {
                const double *__restrict row = A + i * n + j0;
                double *__restrict yp = y + j0;
                double t = tmp[i];

                for (k = 0; k < len; ++k) {
                    yp[k] += row[k] * t;
                }
            }
        }
    }
}

void atax(long m, long n, const double *A, const double *x,
          double *y, double *tmp)
{
    atax_impl(m, n, A, x, y, tmp);
}
