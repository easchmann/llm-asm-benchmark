/* gemver:  A += u1*v1^T + u2*v2^T;  x += beta*A^T*y + z;  w += alpha*A*x
 *
 * A is an n x n matrix in row-major order.  All arrays are disjoint and n >= 1;
 * A, x and w are updated in place.
 *
 * Everything is written so that gcc (-O2/-O3) vectorises it without needing
 * unsafe maths:
 *   - the A update and the transposed product have no floating point
 *     reduction across the vectorised loop;
 *   - the transposed product keeps 8 rows of x in registers while streaming
 *     through A and y, so x is loaded and stored only once per 8 rows;
 *   - the final dot product is manually unrolled into 8 independent
 *     accumulation chains, which the SLP vectoriser packs together (each chain
 *     keeps its own order, so no associative maths is required).
 * Operation order matches the specification up to harmless (FMA) rounding.
 */

void gemver(long n, double alpha, double beta,
            double *A,
            const double *u1, const double *v1,
            const double *u2, const double *v2,
            double *w, double *x,
            const double *y, const double *z)
{
    /* The operands are guaranteed not to overlap: give gcc that information. */
    double * restrict Ar = A;
    double * restrict wr = w;
    double * restrict xr = x;
    const double * restrict u1r = u1;
    const double * restrict v1r = v1;
    const double * restrict u2r = u2;
    const double * restrict v2r = v2;
    const double * restrict yr  = y;
    const double * restrict zr  = z;

    long i, j;

    /* ---- 1)  A[i][j] += u1[i] * v1[j] + u2[i] * v2[j] ---- */
    for (i = 0; i < n; ++i) {
        double * const arow = Ar + i * n;
        const double t1 = u1r[i];
        const double t2 = u2r[i];

        for (j = 0; j < n; ++j) {
            const double p1 = t1 * v1r[j];
            const double p2 = t2 * v2r[j];
            arow[j] = (arow[j] + p1) + p2;
        }
    }

    /* ---- 2) + 3)  x[i] += beta * sum_j A[j][i] * y[j];  x[i] += z[i] ---- */
    {
        const long nfull = n & ~7L;   /* rows handled in tiles of 8 */
        long ii;

        for (ii = 0; ii < nfull; ii += 8) {
            double a0 = xr[ii + 0], a1 = xr[ii + 1];
            double a2 = xr[ii + 2], a3 = xr[ii + 3];
            double a4 = xr[ii + 4], a5 = xr[ii + 5];
            double a6 = xr[ii + 6], a7 = xr[ii + 7];

            for (j = 0; j < n; ++j) {
                const double s = beta * yr[j];
                const double * const acol = Ar + j * n + ii;

                a0 += s * acol[0];
                a1 += s * acol[1];
                a2 += s * acol[2];
                a3 += s * acol[3];
                a4 += s * acol[4];
                a5 += s * acol[5];
                a6 += s * acol[6];
                a7 += s * acol[7];
            }

            xr[ii + 0] = a0 + zr[ii + 0];
            xr[ii + 1] = a1 + zr[ii + 1];
            xr[ii + 2] = a2 + zr[ii + 2];
            xr[ii + 3] = a3 + zr[ii + 3];
            xr[ii + 4] = a4 + zr[ii + 4];
            xr[ii + 5] = a5 + zr[ii + 5];
            xr[ii + 6] = a6 + zr[ii + 6];
            xr[ii + 7] = a7 + zr[ii + 7];
        }

        if (ii < n) {                      /* at most 7 remaining rows */
            double acc[8];
            const long len = n - ii;
            long k;

            for (k = 0; k < len; ++k) {
                acc[k] = xr[ii + k];
            }

            for (j = 0; j < n; ++j) {
                const double s = beta * yr[j];
                const double * const acol = Ar + j * n + ii;

                for (k = 0; k < len; ++k) {
                    acc[k] += s * acol[k];
                }
            }

            for (k = 0; k < len; ++k) {
                xr[ii + k] = acc[k] + zr[ii + k];
            }
        }
    }

    /* ---- 4)  w[i] += alpha * sum_j A[i][j] * x[j] ---- */
    for (i = 0; i < n; ++i) {
        const double * const arow = Ar + i * n;
        double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
        double s4 = 0.0, s5 = 0.0, s6 = 0.0, s7 = 0.0;

        j = 0;
        for (; j + 7 < n; j += 8) {
            s0 += arow[j + 0] * xr[j + 0];
            s1 += arow[j + 1] * xr[j + 1];
            s2 += arow[j + 2] * xr[j + 2];
            s3 += arow[j + 3] * xr[j + 3];
            s4 += arow[j + 4] * xr[j + 4];
            s5 += arow[j + 5] * xr[j + 5];
            s6 += arow[j + 6] * xr[j + 6];
            s7 += arow[j + 7] * xr[j + 7];
        }

        {
            double s = s0 + s1 + s2 + s3 + s4 + s5 + s6 + s7;

            for (; j < n; ++j) {
                s += arow[j] * xr[j];
            }

            wr[i] += alpha * s;
        }
    }
}
