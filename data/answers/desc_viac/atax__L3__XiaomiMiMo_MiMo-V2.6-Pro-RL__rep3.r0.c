/*
 * ATAX: y = (A^T * (A * x))
 *
 * A is m x n, row-major: A[i*n + j] = element (i, j)
 * x: length n, y: length n, tmp: length m (scratch for the intermediate A*x)
 *
 * No inline assembly / intrinsics, plain C11, gcc on x86-64.
 */

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j, j0, jb;

    /*
     * Phase 1: tmp = A * x
     *
     * The column range x[j0 : j0+jb] (and the matching slice of every row of A)
     * is kept in cache while all m rows are processed, so the vector x is not
     * streamed from memory m independent times when n is large. The summation
     * for each tmp[i] still happens in strictly increasing j order, which gives
     * the same rounding behaviour as a naive loop.
     */
    {
        const long block = 64;

        for (i = 0; i < m; ++i) {
            tmp[i] = 0.0;
        }

        for (j0 = 0; j0 < n; j0 += block) {
            jb = n - j0;
            if (jb > block) {
                jb = block;
            }

            for (i = 0; i < m; ++i) {
                const double *row = A + (size_t)i * (size_t)n + (size_t)j0;
                double s = tmp[i];

                for (j = 0; j < jb; ++j) {
                    s += row[j] * x[j0 + j];
                }
                tmp[i] = s;
            }
        }
    }

    /*
     * Phase 2: y = A^T * tmp = sum_i tmp[i] * A[i, :]^T
     *
     * Rows of A are read contiguously in row-major order; tmp[i] is loaded
     * once per row and stays in a register for the whole inner loop.
     */
    for (j = 0; j < n; ++j) {
        y[j] = 0.0;
    }

    for (i = 0; i < m; ++i) {
        const double *row = A + (size_t)i * (size_t)n;
        const double t = tmp[i];

        for (j = 0; j < n; ++j) {
            y[j] += row[j] * t;
        }
    }
}
