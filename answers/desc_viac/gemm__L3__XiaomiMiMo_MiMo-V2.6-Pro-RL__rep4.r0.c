/* --------------------------------------------------------------------------
 *  gemm :  C := alpha * A * B + beta * C
 *
 *      A : ni x nk ,   B : nk x nj ,   C : ni x nj      (both row-major)
 *
 *  Blocking:
 *    - j is cut into panels of LGM_NJB columns; the matching slice of B is
 *      then re-used while all rows of A are processed,
 *    - k is cut into slices of LGM_KS elements; a whole slice is accumulated
 *      in registers (an LGM_MR x LGM_NR tile) before touching C again,
 *    - i is cut into blocks of LGM_MB rows.
 *
 *  The innermost kernel is written with plain, unrolled scalar expressions
 *  (no intrinsics / asm) so gcc can vectorise them.
 * ------------------------------------------------------------------------ */

#define LGM_MR   8      /* rows    of one micro tile                       */
#define LGM_NR   4      /* columns of one micro tile                       */
#define LGM_KS 128      /* k blocking                                      */
#define LGM_MB  32      /* i blocking                                      */
#define LGM_NJB 256     /* j blocking                                      */

/* ---- code generation helpers for the register tile ---------------------- */

#define LGM_DECL(i)                                     \
    double t##i##0 = 0.0, t##i##1 = 0.0,                \
           t##i##2 = 0.0, t##i##3 = 0.0

#define LGM_ACC(i) do {                                 \
        const double av = ap[(long)(i) * lda + k];      \
        t##i##0 += av * b0;                             \
        t##i##1 += av * b1;                             \
        t##i##2 += av * b2;                             \
        t##i##3 += av * b3;                             \
    } while (0)

#define LGM_ST(i) do {                                  \
        double *cr = cp + (long)(i) * ldc;              \
        cr[0] += alpha * t##i##0;                       \
        cr[1] += alpha * t##i##1;                       \
        cr[2] += alpha * t##i##2;                       \
        cr[3] += alpha * t##i##3;                       \
    } while (0)

/* ---- micro kernel (full LGM_MR x LGM_NR tile) --------------------------- */

static void lgemm_micro(long kcnt,
                        const double * restrict ap, long lda,
                        const double * restrict b,  long ldb,
                        double       * restrict cp, long ldc,
                        double alpha)
{
    long k;
    double b0, b1, b2, b3;

    LGM_DECL(0); LGM_DECL(1); LGM_DECL(2); LGM_DECL(3);
    LGM_DECL(4); LGM_DECL(5); LGM_DECL(6); LGM_DECL(7);

    for (k = 0; k < kcnt; ++k) {
        const double *bp = b + k * ldb;
        b0 = bp[0]; b1 = bp[1]; b2 = bp[2]; b3 = bp[3];
        LGM_ACC(0); LGM_ACC(1); LGM_ACC(2); LGM_ACC(3);
        LGM_ACC(4); LGM_ACC(5); LGM_ACC(6); LGM_ACC(7);
    }

    LGM_ST(0); LGM_ST(1); LGM_ST(2); LGM_ST(3);
    LGM_ST(4); LGM_ST(5); LGM_ST(6); LGM_ST(7);
}

/* ---- slow path used only for the last partial rows/columns -------------- */

static void lgemm_partial(long rows, long cols, long kcnt,
                          const double * restrict ap, long lda,
                          const double * restrict b,  long ldb,
                          double       * restrict cp, long ldc,
                          double alpha)
{
    long i, j, k;

    for (i = 0; i < rows; ++i) {
        const double *aps = ap + i * lda;
        double       *cr  = cp + i * ldc;

        for (j = 0; j < cols; ++j) {
            double s = 0.0;
            for (k = 0; k < kcnt; ++k) {
                s += aps[k] * b[k * ldb + j];
            }
            cr[j] += alpha * s;
        }
    }
}

/* ------------------------------------------------------------------------ */

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    double       * restrict c = C;
    const double * restrict a = A;
    const double * restrict b = B;

    const long lda = nk;
    const long ldb = nj;
    const long ldc = nj;

    long ic, jc, k0, ir, jr;

    /* C := beta * C  ( beta = 0 is treated as "C is not referenced" )     */
    if (beta == 0.0) {
        for (ir = 0; ir < ni; ++ir) {
            double *cr = c + ir * ldc;
            for (jc = 0; jc < nj; ++jc) {
                cr[jc] = 0.0;
            }
        }
    } else if (beta != 1.0) {
        for (ir = 0; ir < ni; ++ir) {
            double *cr = c + ir * ldc;
            for (jc = 0; jc < nj; ++jc) {
                cr[jc] = beta * cr[jc];
            }
        }
    }

    if (alpha == 0.0) {
        return;
    }

    for (jc = 0; jc < nj; jc += LGM_NJB) {
        const long jc_end = (nj - jc < LGM_NJB) ? nj : (jc + LGM_NJB);

        for (k0 = 0; k0 < nk; k0 += LGM_KS) {
            const long kcnt = (nk - k0 < LGM_KS) ? (nk - k0) : LGM_KS;

            for (ic = 0; ic < ni; ic += LGM_MB) {
                const long ic_end = (ni - ic < LGM_MB) ? ni : (ic + LGM_MB);

                for (ir = ic; ir < ic_end; ir += LGM_MR) {
                    long rows = ni - ir;
                    const double *ap;

                    if (rows > LGM_MR) {
                        rows = LGM_MR;
                    }
                    ap = a + ir * lda + k0;

                    for (jr = jc; jr < jc_end; jr += LGM_NR) {
                        long cols = nj - jr;
                        const double *bp;
                        double       *cp;

                        if (cols > LGM_NR) {
                            cols = LGM_NR;
                        }
                        bp = b + k0 * ldb + jr;
                        cp = c + ir * ldc + jr;

                        if (rows == LGM_MR && cols == LGM_NR) {
                            lgemm_micro(kcnt, ap, lda, bp, ldb, cp, ldc, alpha);
                        } else {
                            lgemm_partial(rows, cols, kcnt,
                                          ap, lda, bp, ldb, cp, ldc, alpha);
                        }
                    }
                }
            }
        }
    }
}
