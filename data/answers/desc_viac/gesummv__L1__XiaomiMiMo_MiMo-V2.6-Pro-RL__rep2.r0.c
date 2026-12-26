/*
 * gesummv
 *
 *   tmp[i] = sum_j A[i][j] * x[j]
 *   y[i]   = alpha * tmp[i] + beta * (sum_j B[i][j] * x[j])
 *
 * A and B are n x n, row-major: element (i,j) at index i*n + j.
 * tmp is scratch (its final contents are not checked), x is input,
 * y is output only.  No arrays overlap.
 *
 * Accumulation is performed strictly in increasing j for every output
 * element, just like the plain reference loop, so results are bit
 * identical to the naive formulation.  Rows are handled two at a time
 * only to give each element of x a shorter trip through the caches and
 * to expose independent accumulation chains; this does not change any
 * summation order.
 */

void gesummv(long n, double alpha, double beta,
             const double *A, const double *B,
             double *tmp, const double *x, double *y)
{
    long i = 0;

    /* Two rows per pass: x[j] is shared by the four accumulators. */
    for (; i + 1 < n; i += 2) {
        const double *A0 = A + i * n;
        const double *A1 = A0 + n;
        const double *B0 = B + i * n;
        const double *B1 = B0 + n;
        double s0 = 0.0, t0 = 0.0;
        double s1 = 0.0, t1 = 0.0;
        long j;

        for (j = 0; j < n; j++) {
            double xj = x[j];
            s0 += A0[j] * xj;
            t0 += B0[j] * xj;
            s1 += A1[j] * xj;
            t1 += B1[j] * xj;
        }

        tmp[i]     = s0;
        y[i]       = alpha * s0 + beta * t0;
        tmp[i + 1] = s1;
        y[i + 1]   = alpha * s1 + beta * t1;
    }

    /* Tail row (present only when n is odd). */
    for (; i < n; i++) {
        const double *Ai = A + i * n;
        const double *Bi = B + i * n;
        double s = 0.0, t = 0.0;
        long j;

        for (j = 0; j < n; j++) {
            double xj = x[j];
            s += Ai[j] * xj;
            t += Bi[j] * xj;
        }

        tmp[i] = s;
        y[i]   = alpha * s + beta * t;
    }
}
