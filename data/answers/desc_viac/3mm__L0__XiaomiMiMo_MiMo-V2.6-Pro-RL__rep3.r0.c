/*
 * mm3 --- G = (A * B) * (C * D)
 *
 *   A : ni x nk       B : nk x nj   ->   E : ni x nj
 *   C : nj x nm       D : nm x nl   ->   F : nj x nl
 *   E : ni x nj       F : nj x nl   ->   G : ni x nl
 *
 * All matrices are row-major: element (i,j) of a matrix with c columns is at
 * index i*c + j.  The buffers never overlap.  E and F are scratch (their final
 * contents are irrelevant), G is the result.
 *
 * The implementation performs each product with cache blocking plus a k
 * unrolled inner loop whose j loop is unit-stride for both operands, so the
 * compiler can auto-vectorize it.  Inside every output tile the k values are
 * applied strictly in increasing order, exactly like the reference loops.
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

/* Z (m x n) = X (m x kdim) * Y (kdim x n), row-major. */
static void mm_mul(long m, long n, long kdim,
                   const double * restrict X,
                   const double * restrict Y,
                   double * restrict Z)
{
    long MR, NR;

    /*
     * Tile sizes: MR x NR doubles of Z (~16 KiB) together with the few rows
     * of Y that feed it stay in the L1/L2 caches while the whole k range is
     * walked.  The alternative tilt is used so that X and Y are each re-read
     * a comparable number of times regardless of the matrix shapes.
     */
    if (m >= n) {
        MR = 64;
        NR = 32;
    } else {
        MR = 32;
        NR = 64;
    }

    const size_t nz = (size_t)n;      /* row stride of Y and Z */
    const size_t kd = (size_t)kdim;   /* row stride of X       */

    for (long i0 = 0; i0 < m; i0 += MR) {
        const long ir = (m - i0 < MR) ? (m - i0) : MR;

        for (long j0 = 0; j0 < n; j0 += NR) {
            const long jr = (n - j0 < NR) ? (n - j0) : NR;

            double * const zlk = Z + (size_t)i0 * nz + (size_t)j0;
            const double * const ylk = Y + (size_t)j0;
            const double * const xlk = X + (size_t)i0 * kd;

            /* clear the destination tile */
            for (long i = 0; i < ir; ++i) {
                double * zr = zlk + (size_t)i * nz;
                for (long j = 0; j < jr; ++j)
                    zr[j] = 0.0;
            }

            long k = 0;

            /* Main pass: four consecutive k values are accumulated in a
             * register before Z is written back.  This cuts the store traffic
             * to a quarter while the k order is preserved. */
            for (; k + 4 <= kdim; k += 4) {
                const double * const bp0 = ylk + (size_t)(k + 0) * nz;
                const double * const bp1 = ylk + (size_t)(k + 1) * nz;
                const double * const bp2 = ylk + (size_t)(k + 2) * nz;
                const double * const bp3 = ylk + (size_t)(k + 3) * nz;

                const double * ap = xlk + (size_t)k;
                double * zp = zlk;

                for (long i = 0; i < ir; ++i, ap += kd, zp += nz) {
                    const double a0 = ap[0];
                    const double a1 = ap[kd];
                    const double a2 = ap[2 * kd];
                    const double a3 = ap[3 * kd];

                    for (long j = 0; j < jr; ++j) {
                        double t = zp[j];
                        t += a0 * bp0[j];
                        t += a1 * bp1[j];
                        t += a2 * bp2[j];
                        t += a3 * bp3[j];
                        zp[j] = t;
                    }
                }
            }

            /* Remaining k values, still added in increasing order. */
            for (; k < kdim; ++k) {
                const double * const bp = ylk + (size_t)k * nz;

                const double * ap = xlk + (size_t)k;
                double * zp = zlk;

                for (long i = 0; i < ir; ++i, ap += kd, zp += nz) {
                    const double a = *ap;
                    for (long j = 0; j < jr; ++j)
                        zp[j] += a * bp[j];
                }
            }
        }
    }
}
