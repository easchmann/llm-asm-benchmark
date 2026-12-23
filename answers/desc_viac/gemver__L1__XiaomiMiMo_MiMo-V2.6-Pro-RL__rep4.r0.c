/* gemver.c
 *
 *     for (i,j) A[i][j] <- A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
 *     for (i)   x[i]    <- x[i] + beta  * sum_j A[j][i]*y[j]
 *     for (i)   x[i]    <- x[i] + z[i]
 *     for (i)   w[i]    <- w[i] + alpha * sum_j A[i][j]*x[j]
 *
 * Plain C11, no headers are needed (all indices are long).
 *
 * Notes on the structure:
 *  - Every inner loop is unit stride so the compiler can vectorize it.
 *  - The summations are carried out exactly in the order implied by the
 *    definition above: each accumulator is a named scalar (or one entry of
 *    a small private block) that is updated for j = 0,1,2,...,n-1 in that
 *    order, and the scaling by alpha/beta and the final addition to w/x
 *    happen only after the whole sum has been formed.
 *  - Block 2 forms the columns sums in a small cache resident buffer while
 *    streaming A row-major, so no scattered column accesses are needed.
 *  - Block 4 processes 8 rows at a time; the eight row accumulators are
 *    independent, which lets the processor keep many loads/adds in flight
 *    even though each individual sum stays strictly in bookkeeping order.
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
    const long N = n;

    /* ---- 1) A <- A + u1*v1^T + u2*v2^T ------------------------------ */
    for (long i = 0; i < N; ++i) {
        const double a1 = u1[i];
        const double a2 = u2[i];
        double * const Ai = A + i * N;

        for (long j = 0; j < N; ++j) {
            /* (((A + u1*v1) + u2*v2)), exactly as written in the spec */
            Ai[j] = (Ai[j] + a1 * v1[j]) + a2 * v2[j];
        }
    }

    /* ---- 2) x <- x + beta * A^T * y --------------------------------- */
    {
        enum { XBLK = 256 };
        double s[XBLK];

        for (long i0 = 0; i0 < N; i0 += XBLK) {
            long ib = N - i0;
            if (ib > XBLK) ib = XBLK;

            for (long k = 0; k < ib; ++k) s[k] = 0.0;

            /* s[k] = sum_j A[j][i0+k] * y[j], additions in increasing j */
            for (long j = 0; j < N; ++j) {
                const double yj = y[j];
                const double * const Aj = A + j * N + i0;

                for (long k = 0; k < ib; ++k) {
                    s[k] += Aj[k] * yj;
                }
            }

            for (long k = 0; k < ib; ++k) {
                const long i = i0 + k;
                x[i] = x[i] + beta * s[k];
            }
        }
    }

    /* ---- 3) x <- x + z ---------------------------------------------- */
    for (long i = 0; i < N; ++i) {
        x[i] = x[i] + z[i];
    }

    /* ---- 4) w <- w + alpha * A * x ---------------------------------- */
    {
        long i = 0;

        for (; i + 8 <= N; i += 8) {
            const double * const a0 = A + (i + 0) * N;
            const double * const a1 = A + (i + 1) * N;
            const double * const a2 = A + (i + 2) * N;
            const double * const a3 = A + (i + 3) * N;
            const double * const a4 = A + (i + 4) * N;
            const double * const a5 = A + (i + 5) * N;
            const double * const a6 = A + (i + 6) * N;
            const double * const a7 = A + (i + 7) * N;

            double r0 = 0.0, r1 = 0.0, r2 = 0.0, r3 = 0.0;
            double r4 = 0.0, r5 = 0.0, r6 = 0.0, r7 = 0.0;

            /* each r reaches the sum of its row with j = 0,1,2,...,N-1 */
            for (long j = 0; j < N; ++j) {
                const double xj = x[j];
                r0 += a0[j] * xj;
                r1 += a1[j] * xj;
                r2 += a2[j] * xj;
                r3 += a3[j] * xj;
                r4 += a4[j] * xj;
                r5 += a5[j] * xj;
                r6 += a6[j] * xj;
                r7 += a7[j] * xj;
            }

            w[i + 0] = w[i + 0] + alpha * r0;
            w[i + 1] = w[i + 1] + alpha * r1;
            w[i + 2] = w[i + 2] + alpha * r2;
            w[i + 3] = w[i + 3] + alpha * r3;
            w[i + 4] = w[i + 4] + alpha * r4;
            w[i + 5] = w[i + 5] + alpha * r5;
            w[i + 6] = w[i + 6] + alpha * r6;
            w[i + 7] = w[i + 7] + alpha * r7;
        }

        for (; i < N; ++i) {
            const double * const ai = A + i * N;
            double r = 0.0;

            for (long j = 0; j < N; ++j) {
                r += ai[j] * x[j];
            }

            w[i] = w[i] + alpha * r;
        }
    }
}
