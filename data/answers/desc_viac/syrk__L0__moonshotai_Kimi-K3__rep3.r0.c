/*
 * syrk -- C_lower = beta * C_lower + alpha * A * A^T
 *
 * C: n x n row-major, only entries (i, j) with j <= i are updated.
 * A: n x m row-major.
 *
 * Strategy: scale the lower triangle of C by beta, then accumulate
 * alpha * A * A^T using a 4x4 register tile.  Each tile computes the
 * 16 dot products of four rows of A with four rows of A in one pass
 * over k, using 16 independent scalar accumulators for instruction
 * level parallelism.  Boundary tiles clamp their row pointers to a
 * valid row (row 0) and simply discard the unused results, so no
 * out-of-bounds access ever occurs.  Plain C11, no intrinsics.
 */

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    /* C and A are known not to overlap; local restrict pointers let the
       compiler schedule loads/stores aggressively. */
    double *restrict c = C;
    const double *restrict a = A;

    /* Step 1: lower triangle of C (j <= i) scaled by beta. */
    if (beta != 1.0) {
        for (long i = 0; i < n; ++i) {
            double *ci = c + i * n;
            long len = i + 1;
            long j = 0;
            for (; j + 4 <= len; j += 4) {
                ci[j + 0] *= beta;
                ci[j + 1] *= beta;
                ci[j + 2] *= beta;
                ci[j + 3] *= beta;
            }
            for (; j < len; ++j)
                ci[j] *= beta;
        }
    }

    if (alpha == 0.0)
        return;

    /* Step 2: accumulate alpha * A * A^T into the lower triangle. */
    for (long i0 = 0; i0 < n; i0 += 4) {
        /* Rows i0..imax form this block (imax < i0 + 3 near the end). */
        long imax = i0 + 3;
        if (imax >= n)
            imax = n - 1;

        const double *r0 = a + i0 * m;
        const double *r1 = (i0 + 1 <= imax) ? r0 + m     : a;
        const double *r2 = (i0 + 2 <= imax) ? r0 + 2 * m : a;
        const double *r3 = (i0 + 3 <= imax) ? r0 + 3 * m : a;

        for (long j0 = 0; j0 <= imax; j0 += 4) {
            const double *q0 = a + j0 * m;
            const double *q1 = (j0 + 1 <= imax) ? q0 + m     : a;
            const double *q2 = (j0 + 2 <= imax) ? q0 + 2 * m : a;
            const double *q3 = (j0 + 3 <= imax) ? q0 + 3 * m : a;

            /* 16 dot products: s_rc = sum_k A[(i0+r)][k] * A[(j0+c)][k] */
            double s00 = 0.0, s01 = 0.0, s02 = 0.0, s03 = 0.0;
            double s10 = 0.0, s11 = 0.0, s12 = 0.0, s13 = 0.0;
            double s20 = 0.0, s21 = 0.0, s22 = 0.0, s23 = 0.0;
            double s30 = 0.0, s31 = 0.0, s32 = 0.0, s33 = 0.0;

            for (long k = 0; k < m; ++k) {
                double v0 = r0[k], v1 = r1[k], v2 = r2[k], v3 = r3[k];
                double w0 = q0[k], w1 = q1[k], w2 = q2[k], w3 = q3[k];

                s00 += v0 * w0; s01 += v0 * w1; s02 += v0 * w2; s03 += v0 * w3;
                s10 += v1 * w0; s11 += v1 * w1; s12 += v1 * w2; s13 += v1 * w3;
                s20 += v2 * w0; s21 += v2 * w1; s22 += v2 * w2; s23 += v2 * w3;
                s30 += v3 * w0; s31 += v3 * w1; s32 += v3 * w2; s33 += v3 * w3;
            }

            /* Store only entries on or below the diagonal whose row and
               column are actually part of this (possibly partial) tile. */
#define SYRK_UPD(rr, cc, s)                          \
            do {                                     \
                long ig_ = i0 + (rr);                \
                long jg_ = j0 + (cc);                \
                if (jg_ <= ig_ && ig_ <= imax)       \
                    c[ig_ * n + jg_] += alpha * (s); \
            } while (0)

            SYRK_UPD(0, 0, s00); SYRK_UPD(0, 1, s01);
            SYRK_UPD(0, 2, s02); SYRK_UPD(0, 3, s03);
            SYRK_UPD(1, 0, s10); SYRK_UPD(1, 1, s11);
            SYRK_UPD(1, 2, s12); SYRK_UPD(1, 3, s13);
            SYRK_UPD(2, 0, s20); SYRK_UPD(2, 1, s21);
            SYRK_UPD(2, 2, s22); SYRK_UPD(2, 3, s23);
            SYRK_UPD(3, 0, s30); SYRK_UPD(3, 1, s31);
            SYRK_UPD(3, 2, s32); SYRK_UPD(3, 3, s33);

#undef SYRK_UPD
        }
    }
}
