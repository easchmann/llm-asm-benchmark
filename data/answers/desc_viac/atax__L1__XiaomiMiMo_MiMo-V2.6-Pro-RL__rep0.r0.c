/*
 * y = A^T * (A * x)
 *
 * A : m x n, row-major; x : n; y : n (output); tmp : m (output).
 *
 *   tmp[i] = sum_j ( A[i][j] * x[j] )   (j increasing)
 *   y[j]   = sum_i ( A[i][j] * tmp[i] ) (i increasing)
 *
 * Both always use that exact addition order, so the rounding of every sum is
 * identical to a plain nested implementation of the specification.  The only
 * changes vs. a literal transcription are (a) the per-row dot products of
 * different rows are interleaved to hide the FMA dependency latency, and
 * (b) the A^T*tmp product is applied through a small column tile so the piece
 * of y being updated stays in cache while the rows are streamed.
 */

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    const double * restrict a = A;
    const double * restrict p = x;
    double * restrict yy = y;
    double * restrict tt = tmp;

    long i, j;

    /* ------------------------- tmp = A * x ---------------------------- */

    i = 0;
    for (; i + 8 <= m; i += 8) {
        const double * r0 = a + (i + 0) * n;
        const double * r1 = a + (i + 1) * n;
        const double * r2 = a + (i + 2) * n;
        const double * r3 = a + (i + 3) * n;
        const double * r4 = a + (i + 4) * n;
        const double * r5 = a + (i + 5) * n;
        const double * r6 = a + (i + 6) * n;
        const double * r7 = a + (i + 7) * n;

        double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
        double s4 = 0.0, s5 = 0.0, s6 = 0.0, s7 = 0.0;

        for (j = 0; j < n; ++j) {
            const double xj = p[j];
            s0 += r0[j] * xj;
            s1 += r1[j] * xj;
            s2 += r2[j] * xj;
            s3 += r3[j] * xj;
            s4 += r4[j] * xj;
            s5 += r5[j] * xj;
            s6 += r6[j] * xj;
            s7 += r7[j] * xj;
        }

        tt[i + 0] = s0;
        tt[i + 1] = s1;
        tt[i + 2] = s2;
        tt[i + 3] = s3;
        tt[i + 4] = s4;
        tt[i + 5] = s5;
        tt[i + 6] = s6;
        tt[i + 7] = s7;
    }

    for (; i < m; ++i) {
        const double * r = a + i * n;
        double s = 0.0;
        for (j = 0; j < n; ++j) {
            s += r[j] * p[j];
        }
        tt[i] = s;
    }

    /* ------------------------- y = A^T * tmp -------------------------- */

    const long jb = 64;
    for (long j0 = 0; j0 < n; j0 += jb) {
        long j1 = j0 + jb;
        if (j1 > n) {
            j1 = n;
        }

        const long len = j1 - j0;
        double * yt = yy + j0;

        for (j = 0; j < len; ++j) {
            yt[j] = 0.0;
        }

        for (i = 0; i < m; ++i) {
            const double * r = a + i * n + j0;
            const double ti = tt[i];

            for (j = 0; j < len; ++j) {
                yt[j] += r[j] * ti;
            }
        }
    }
}
