/*
 * gemm :  C = alpha * A * B + beta * C
 *
 * Memory layout (row major):
 *   A : ni x nk,  element (i,k) is at A[i*nk + k]
 *   B : nk x nj,  element (k,j) is at B[k*nj + j]
 *   C : ni x nj,  element (i,j) is at C[i*nj + j]
 *
 * Plain C11, no intrinsics, no inline assembly, no external calls.
 *
 * Structure
 * ---------
 * The classical triple loop is used in the i-k-j order, cut into cache
 * sized blocks:
 *
 *   1) C = beta * C              (the old contents of C are used once and
 *                                 exactly once, then the product is added)
 *   2) C += alpha * A * B        (accumulated block by block)
 *
 * For a fixed row of C the innermost sweep over j is unit stride in both B
 * and C and contains no FP reduction, so gcc vectorises it (at -O2 and
 * above) while staying bit faithful to the statement C = alpha*A*B + beta*C
 * up to harmless re-association of the k-summation.
 *
 * The block parameters below only set the working set of the inner loops;
 * correctness never depends on them.
 */

#define GEMM_MC   64     /* rows  of A and C processed at once          */
#define GEMM_KC  128     /* inner dimension (rows of B) processed       */
#define GEMM_NC  256     /* columns of B and C processed at once        */

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    double       * restrict c = C;
    const double * restrict a = A;
    const double * restrict b = B;

    /* -------- step 1:  C = beta * C ------------------------------------ */
    if (beta != 1.0) {
        for (long i = 0; i < ni; ++i) {
            double *cr = c + i * nj;
            for (long j = 0; j < nj; ++j) {
                cr[j] *= beta;
            }
        }
    }

    /* -------- step 2:  C += alpha * A * B, one cache block at a time ---- */
    for (long i0 = 0; i0 < ni; i0 += GEMM_MC) {
        long i1 = i0 + GEMM_MC < ni ? i0 + GEMM_MC : ni;

        for (long k0 = 0; k0 < nk; k0 += GEMM_KC) {
            long k1 = k0 + GEMM_KC < nk ? k0 + GEMM_KC : nk;

            for (long j0 = 0; j0 < nj; j0 += GEMM_NC) {
                long j1   = j0 + GEMM_NC < nj ? j0 + GEMM_NC : nj;
                long ncol = j1 - j0;

                for (long i = i0; i < i1; ++i) {
                    double       * restrict cr = c + i * nj + j0;
                    const double *ar = a + i * nk + k0;

                    for (long k = k0; k < k1; ++k) {
                        double aik = alpha * (*ar++);
                        const double * restrict br = b + k * nj + j0;

                        for (long j = 0; j < ncol; ++j) {
                            cr[j] += aik * br[j];
                        }
                    }
                }
            }
        }
    }
}
