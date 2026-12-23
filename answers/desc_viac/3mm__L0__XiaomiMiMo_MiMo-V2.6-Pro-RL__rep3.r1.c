/*
 * mm3 --- G = (A * B) * (C * D)
 *
 *   A : ni x nk,  B : nk x nj   ->   E : ni x nj   (scratch)
 *   C : nj x nm,  D : nm x nl   ->   F : nj x nl   (scratch)
 *   E : ni x nj,  F : nj x nl   ->   G : ni x nl   (result)
 *
 * All matrices are stored row-major: element (i, j) of a matrix with c
 * columns lives at index i*c + j.  E and F are scratch space whose final
 * contents are irrelevant, G is the output.  The buffers never overlap.
 *
 * Each product is formed by mm_mul(), a cache-blocked kernel.  Inside an
 * output tile the k dimension is walked in strictly increasing order, so
 * every element of the result is accumulated exactly like the reference
 * loops.  The k loop is unrolled by four: the destination element is then
 * reloaded/stored once per four products, and the four coefficients of X
 * are read from consecutive addresses, which lets gcc auto-vectorize the
 * unit-stride inner j loop.
 */

static void mm_mul(long m, long n, long kdim,
                   const double * restrict X,
                   const double * restrict Y,
                   double * restrict Z);

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    /* E = A * B */
    mm_mul(ni, nj, nk, A, B, E);
    /* F = C * D */
    mm_mul(nj, nl, nm, C, D, F);
    /* G = E * F */
    mm_mul(ni, nl, nj, E, F, G);
}

/*
 * Z (m x n) = X (m x kdim) * Y (kdim x n), all row-major:
 *   X stride = kdim, Y stride = n, Z stride = n.
 */
static void mm_mul(long m, long n, long kdim,
                   const double * restrict X,
                   const double * restrict Y,
                   double * restrict Z)
{
    long MR, NR;

    /*
     * Tile sizes: an MR x NR block of Z is 16 KiB, so Z plus the few rows of
     * Y and X that feed it stay in L1 while the whole k range is walked.
     */
    if (m >= n) {
        MR = 64;
        NR = 32;
    } else {
        MR = 32;
        NR = 64;
    }

    const long zn = n;      /* row stride of Y and Z */
    const long xn = kdim;   /* row stride of X       */

    for (long i0 = 0; i0 < m; i0 += MR) {
        long ir = m - i0;
        if (ir > MR)
            ir = MR;

        for (long j0 = 0; j0 < n; j0 += NR) {
            long jr = n - j0;
            if (jr > NR)
                jr = NR;

            double * const z0 = Z + i0 * zn + j0;
            const double * const y0 = Y + j0;
            const double * const x0 = X + i0 * xn;

            /* clear the destination tile */
            for (long i = 0; i < ir; ++i) {
                double * const zr = z0 + i * zn;
                for (long j = 0; j < jr; ++j)
                    zr[j] = 0.0;
            }

            long k = 0;

            /* Main pass: four consecutive k values per update of Z. */
            for (; k + 4 <= kdim; k += 4) {
                const double * const b0 = y0 + (k    ) * zn;
                const double * const b1 = y0 + (k + 1) * zn;
                const double * const b2 = y0 + (k + 2) * zn;
                const double * const b3 = y0 + (k + 3) * zn;

                const double *ap = x0 + k;
                double *zp = z0;

                for (long i = 0; i < ir; ++i, ap += xn, zp += zn) {
                    const double a0 = ap[0];
                    const double a1 = ap[1];
                    const double a2 = ap[2];
                    const double a3 = ap[3];

                    for (long j = 0; j < jr; ++j) {
                        double t = zp[j];
                        t += a0 * b0[j];
                        t += a1 * b1[j];
                        t += a2 * b2[j];
                        t += a3 * b3[j];
                        zp[j] = t;
                    }
                }
            }

            /* Remaining k values, still added in increasing order. */
            for (; k < kdim; ++k) {
                const double * const b = y0 + k * zn;

                const double *ap = x0 + k;
                double *zp = z0;

                for (long i = 0; i < ir; ++i, ap += xn, zp += zn) {
                    const double a = ap[0];
                    for (long j = 0; j < jr; ++j)
                        zp[j] += a * b[j];
                }
            }
        }
    }
}
