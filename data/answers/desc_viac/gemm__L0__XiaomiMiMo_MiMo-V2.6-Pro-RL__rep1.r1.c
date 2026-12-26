/*
 * gemm:  C = alpha * A * B + beta * C        (all matrices row-major)
 *
 *   A : ni x nk      B : nk x nj      C : ni x nj
 *   element (i, j) of a matrix with c columns is stored at index i*c + j
 *   C is both input and output; the three arrays never overlap.
 *
 * The function is exactly equivalent to
 *
 *   for (i = 0; i < ni; i++) {
 *       for (j = 0; j < nj; j++) C[i*nj + j] *= beta;
 *       for (k = 0; k < nk; k++)
 *           for (j = 0; j < nj; j++)
 *               C[i*nj + j] += alpha * A[i*nk + k] * B[k*nj + j];
 *   }
 *
 * Implementation notes
 * --------------------
 *  - C is scaled by beta first (skipped when beta == 1).
 *  - The problem is cut into panels: IB rows of C, JB columns of C/B and
 *    KC values of k.  For one panel of rows and columns the k dimension is
 *    traversed in ascending order, which keeps an A panel (IB x KC) and a
 *    B panel (KC x JB) in cache while a row of C is updated.
 *  - The inner work is done by a micro-kernel that keeps 8 columns of one
 *    row of C in registers over all kc values of the current k-block and
 *    writes them back only once ("micro8"), so each element of C is loaded
 *    and stored once per k-block.  The few remaining columns (0..7 of the
 *    last tile of a panel) use a simple scalar routine ("microR").
 *  - Every product term is formed as (alpha * A_ik) * B_kj and it is added
 *    to the element of C in ascending order of k, i.e. exactly like the
 *    reference code above (up to the usual last-bit differences caused by
 *    compiler FMA contraction).
 */

#define IB  64      /* rows of C per panel                                */
#define JB  128     /* columns of B/C per panel                           */
#define KC  128     /* values of k per k-block                            */
#define NR  8       /* columns kept in registers by the micro-kernel      */

/*
 * c[0..7] += sum_{k=0..kc-1} (alpha * a[k]) * b[k*ldb + 0..7]
 */
static void micro8(long kc, long ldb, double alpha,
                   const double *a, const double *b, double *c)
{
    double c0 = c[0], c1 = c[1], c2 = c[2], c3 = c[3];
    double c4 = c[4], c5 = c[5], c6 = c[6], c7 = c[7];
    const double *bp = b;
    long k;

    for (k = 0; k < kc; ++k) {
        double av = alpha * a[k];

        c0 += av * bp[0];
        c1 += av * bp[1];
        c2 += av * bp[2];
        c3 += av * bp[3];
        c4 += av * bp[4];
        c5 += av * bp[5];
        c6 += av * bp[6];
        c7 += av * bp[7];

        bp += ldb;
    }

    c[0] = c0;  c[1] = c1;  c[2] = c2;  c[3] = c3;
    c[4] = c4;  c[5] = c5;  c[6] = c6;  c[7] = c7;
}

/*
 * Same for a tail of nr (1..7) columns:
 * c[0..nr-1] += sum_{k=0..kc-1} (alpha * a[k]) * b[k*ldb + 0..nr-1]
 */
static void microR(long nr, long kc, long ldb, double alpha,
                   const double *a, const double *b, double *c)
{
    long j, k;

    for (j = 0; j < nr; ++j) {
        double acc = c[j];
        const double *bp = b + j;

        for (k = 0; k < kc; ++k) {
            acc += (alpha * a[k]) * bp[0];
            bp += ldb;
        }

        c[j] = acc;
    }
}

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    long ib, jb, kb, iend, jend, kend, kc, n, t, i, j;

    if (ni <= 0 || nj <= 0) return;

    /* C = beta * C, applied before anything is accumulated. */
    if (beta != 1.0) {
        for (i = 0; i < ni; ++i) {
            double *cr = C + i * nj;
            for (j = 0; j < nj; ++j) {
                cr[j] *= beta;
            }
        }
    }

    if (nk <= 0) return;

    for (ib = 0; ib < ni; ib += IB) {
        iend = ib + IB;
        if (iend > ni) iend = ni;

        for (jb = 0; jb < nj; jb += JB) {
            jend = jb + JB;
            if (jend > nj) jend = nj;
            n = jend - jb;

            for (kb = 0; kb < nk; kb += KC) {
                kend = kb + KC;
                if (kend > nk) kend = nk;
                kc = kend - kb;

                for (i = ib; i < iend; ++i) {
                    double *cr = C + i * nj + jb;
                    const double *ar = A + i * nk + kb;
                    const double *br = B + kb * nj + jb;

                    for (t = 0; t + NR <= n; t += NR) {
                        micro8(kc, nj, alpha, ar, br + t, cr + t);
                    }
                    if (t < n) {
                        microR(n - t, kc, nj, alpha, ar, br + t, cr + t);
                    }
                }
            }
        }
    }
}
