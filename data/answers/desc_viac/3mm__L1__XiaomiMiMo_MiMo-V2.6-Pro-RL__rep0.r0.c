/*
 * mm3 - three chained matrix multiplications (row-major)
 *
 *      E = A * B    (ni x nk) * (nk x nj) -> (ni x nj)      E is scratch
 *      F = C * D    (nj x nm) * (nm x nl) -> (nj x nl)      F is scratch
 *      G = E * F    (ni x nj) * (nj x nl) -> (ni x nl)      G is the output
 *
 * Element (r, c) of a matrix with "w" columns lives at index r*w + c.
 * All matrices are distinct (no aliasing).
 *
 * The products are evaluated by a cache blocked, register blocked GEMM
 * kernel: the accumulator of every output element is updated in
 * increasing order of the inner (k) index, so the results are identical
 * to those of the plain triple loop.
 */

/* Blocking parameters for the cache hierarchy. */
#define MC 32   /* rows of a C tile                          */
#define NC 64   /* columns of a C tile                       */
#define KC 16   /* inner (k) dimension of a panel            */

/*
 * C = A * B with C: m x n, A: m x k, B: k x n, all row-major.
 * On entry C is undefined, on exit C holds the product.
 */
static void
gemm(long m, long n, long k,
     double * restrict C,
     const double * restrict A,
     const double * restrict B)
{
    long i0, j0, k0;
    long imax, jmax, kmax, jfull;
    long i, j, jj, p;

    /* ---- zero the result ---------------------------------------- */
    for (i = 0; i < m; ++i) {
        double * restrict c = C + i * n;
        for (j = 0; j < n; ++j) {
            c[j] = 0.0;
        }
    }

    /* ---- cache blocked multiplication ---------------------------- */
    for (i0 = 0; i0 < m; i0 += MC) {

        imax = i0 + MC;
        if (imax > m) {
            imax = m;
        }

        for (j0 = 0; j0 < n; j0 += NC) {

            jmax = j0 + NC;
            if (jmax > n) {
                jmax = n;
            }
            /* first column of the remaining, non multiple-of-8 tail */
            jfull = j0 + ((jmax - j0) / 8) * 8;

            for (k0 = 0; k0 < k; k0 += KC) {

                kmax = k0 + KC;
                if (kmax > k) {
                    kmax = k;
                }

                /* --- two neighbouring rows at a time ---------------- */
                for (i = i0; i + 1 < imax; i += 2) {
                    double * restrict c0 = C + i * n;
                    double * restrict c1 = c0 + n;
                    const double * restrict a0 = A + i * k;
                    const double * restrict a1 = a0 + k;

                    j = j0;

                    /* 8 column register tiles */
                    for (; j < jfull; j += 8) {
                        double s0 = c0[j],     s1 = c0[j + 1];
                        double s2 = c0[j + 2], s3 = c0[j + 3];
                        double s4 = c0[j + 4], s5 = c0[j + 5];
                        double s6 = c0[j + 6], s7 = c0[j + 7];
                        double t0 = c1[j],     t1 = c1[j + 1];
                        double t2 = c1[j + 2], t3 = c1[j + 3];
                        double t4 = c1[j + 4], t5 = c1[j + 5];
                        double t6 = c1[j + 6], t7 = c1[j + 7];

                        for (p = k0; p < kmax; ++p) {
                            const double * restrict br = B + p * n + j;
                            const double x0 = a0[p];
                            const double x1 = a1[p];

                            s0 += x0 * br[0];  s1 += x0 * br[1];
                            s2 += x0 * br[2];  s3 += x0 * br[3];
                            s4 += x0 * br[4];  s5 += x0 * br[5];
                            s6 += x0 * br[6];  s7 += x0 * br[7];

                            t0 += x1 * br[0];  t1 += x1 * br[1];
                            t2 += x1 * br[2];  t3 += x1 * br[3];
                            t4 += x1 * br[4];  t5 += x1 * br[5];
                            t6 += x1 * br[6];  t7 += x1 * br[7];
                        }

                        c0[j] = s0;  c0[j + 1] = s1;
                        c0[j + 2] = s2;  c0[j + 3] = s3;
                        c0[j + 4] = s4;  c0[j + 5] = s5;
                        c0[j + 6] = s6;  c0[j + 7] = s7;

                        c1[j] = t0;  c1[j + 1] = t1;
                        c1[j + 2] = t2;  c1[j + 3] = t3;
                        c1[j + 4] = t4;  c1[j + 5] = t5;
                        c1[j + 6] = t6;  c1[j + 7] = t7;
                    }

                    /* trailing columns */
                    for (; j < jmax; ++j) {
                        double u = c0[j];
                        double v = c1[j];
                        for (p = k0; p < kmax; ++p) {
                            const double b = B[p * n + j];
                            u += a0[p] * b;
                            v += a1[p] * b;
                        }
                        c0[j] = u;
                        c1[j] = v;
                    }
                }

                /* --- last row of an odd row block ------------------- */
                for (; i < imax; ++i) {
                    double * restrict c = C + i * n;
                    const double * restrict a = A + i * k;

                    j = j0;

                    for (; j < jfull; j += 8) {
                        double s0 = c[j],     s1 = c[j + 1];
                        double s2 = c[j + 2], s3 = c[j + 3];
                        double s4 = c[j + 4], s5 = c[j + 5];
                        double s6 = c[j + 6], s7 = c[j + 7];

                        for (p = k0; p < kmax; ++p) {
                            const double * restrict br = B + p * n + j;
                            const double x = a[p];

                            s0 += x * br[0];  s1 += x * br[1];
                            s2 += x * br[2];  s3 += x * br[3];
                            s4 += x * br[4];  s5 += x * br[5];
                            s6 += x * br[6];  s7 += x * br[7];
                        }

                        c[j] = s0;  c[j + 1] = s1;
                        c[j + 2] = s2;  c[j + 3] = s3;
                        c[j + 4] = s4;  c[j + 5] = s5;
                        c[j + 6] = s6;  c[j + 7] = s7;
                    }

                    /* trailing columns */
                    for (; j < jmax; ++j) {
                        double u = c[j];
                        for (p = k0; p < kmax; ++p) {
                            u += a[p] * B[p * n + j];
                        }
                        c[j] = u;
                    }
                }
            }
        }
    }
}

void
mm3(long ni, long nj, long nk, long nl, long nm,
    double *E, const double *A, const double *B,
    double *F, const double *C, const double *D,
    double *G)
{
    /* E = A * B  : (ni x nk) * (nk x nj) */
    gemm(ni, nj, nk, E, A, B);

    /* F = C * D  : (nj x nm) * (nm x nl) */
    gemm(nj, nl, nm, F, C, D);

    /* G = E * F  : (ni x nj) * (nj x nl) */
    gemm(ni, nl, nj, G, E, F);
}
