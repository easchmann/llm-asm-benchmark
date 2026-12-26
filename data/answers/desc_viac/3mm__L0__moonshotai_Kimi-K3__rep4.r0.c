/*
 * mm3 -- chained triple matrix multiply:
 *     E = A * B      (ni x nk) * (nk x nj)
 *     F = C * D      (nj x nm) * (nm x nl)
 *     G = E * F      (ni x nj) * (nj x nl)
 *
 * All matrices are stored row-major.  E and F are used as scratch;
 * only G is a checked output.
 *
 * The core routine below computes R = X * Y with 4x4 register tiles
 * in i-k-j accumulation order.  Every output element accumulates its
 * products in the same increasing-k order as the plain triple loop,
 * and the code needs no auxiliary storage, no inline assembly and no
 * SIMD intrinsics -- a conforming C11 compiler can vectorize it.
 */

static void mm3_mul(long m, long k, long n,
                    double *restrict R,
                    const double *restrict X,
                    const double *restrict Y)
{
    long i = 0;

    /* 4x4 register-tiled main loop over complete row groups. */
    for (; i + 4 <= m; i += 4) {
        const double *const X0 = X + (i + 0) * k;
        const double *const X1 = X + (i + 1) * k;
        const double *const X2 = X + (i + 2) * k;
        const double *const X3 = X + (i + 3) * k;

        long j = 0;
        for (; j + 4 <= n; j += 4) {
            const double *const Yj = Y + j;
            double c00 = 0.0, c01 = 0.0, c02 = 0.0, c03 = 0.0;
            double c10 = 0.0, c11 = 0.0, c12 = 0.0, c13 = 0.0;
            double c20 = 0.0, c21 = 0.0, c22 = 0.0, c23 = 0.0;
            double c30 = 0.0, c31 = 0.0, c32 = 0.0, c33 = 0.0;

            for (long p = 0; p < k; p++) {
                const double *const Yp = Yj + p * n;
                const double y0 = Yp[0];
                const double y1 = Yp[1];
                const double y2 = Yp[2];
                const double y3 = Yp[3];
                const double x0 = X0[p];
                const double x1 = X1[p];
                const double x2 = X2[p];
                const double x3 = X3[p];

                c00 += x0 * y0; c01 += x0 * y1; c02 += x0 * y2; c03 += x0 * y3;
                c10 += x1 * y0; c11 += x1 * y1; c12 += x1 * y2; c13 += x1 * y3;
                c20 += x2 * y0; c21 += x2 * y1; c22 += x2 * y2; c23 += x2 * y3;
                c30 += x3 * y0; c31 += x3 * y1; c32 += x3 * y2; c33 += x3 * y3;
            }

            {
                double *const R0 = R + (i + 0) * n + j;
                double *const R1 = R + (i + 1) * n + j;
                double *const R2 = R + (i + 2) * n + j;
                double *const R3 = R + (i + 3) * n + j;
                R0[0] = c00; R0[1] = c01; R0[2] = c02; R0[3] = c03;
                R1[0] = c10; R1[1] = c11; R1[2] = c12; R1[3] = c13;
                R2[0] = c20; R2[1] = c21; R2[2] = c22; R2[3] = c23;
                R3[0] = c30; R3[1] = c31; R3[2] = c32; R3[3] = c33;
            }
        }

        /* Remaining columns (fewer than 4) of these four rows. */
        for (; j < n; j++) {
            double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
            for (long p = 0; p < k; p++) {
                const double y = Y[p * n + j];
                s0 += X0[p] * y;
                s1 += X1[p] * y;
                s2 += X2[p] * y;
                s3 += X3[p] * y;
            }
            R[(i + 0) * n + j] = s0;
            R[(i + 1) * n + j] = s1;
            R[(i + 2) * n + j] = s2;
            R[(i + 3) * n + j] = s3;
        }
    }

    /* Remaining rows (fewer than 4): unit-stride, vectorizable i-k-j. */
    for (; i < m; i++) {
        double *restrict Ri = R + i * n;
        const double *restrict Xi = X + i * k;
        for (long j = 0; j < n; j++)
            Ri[j] = 0.0;
        for (long p = 0; p < k; p++) {
            const double x = Xi[p];
            const double *restrict Yp = Y + p * n;
            for (long j = 0; j < n; j++)
                Ri[j] += x * Yp[j];
        }
    }
}

void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
{
    mm3_mul(ni, nk, nj, E, A, B);   /* E = A * B : (ni x nk)(nk x nj) */
    mm3_mul(nj, nm, nl, F, C, D);   /* F = C * D : (nj x nm)(nm x nl) */
    mm3_mul(ni, nj, nl, G, E, F);   /* G = E * F : (ni x nj)(nj x nl) */
}
