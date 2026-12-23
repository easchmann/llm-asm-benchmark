/*
 * mm3:  G = (A * B) * (C * D)
 *
 *   E = A * B   (ni x nk  *  nk x nj  ->  ni x nj)
 *   F = C * D   (nj x nm  *  nm x nl  ->  nj x nl)
 *   G = E * F   (ni x nj  *  nj x nl  ->  ni x nl)
 *
 * E and F are scratch space (no aliasing with any other argument),
 * hence `restrict` may be used in the internal kernel.
 */

/* Row of 8 accumulators: declaration, update, store.                      */
#define R8_INIT(P)                                                       \
    double P##0 = 0.0, P##1 = 0.0, P##2 = 0.0, P##3 = 0.0,               \
           P##4 = 0.0, P##5 = 0.0, P##6 = 0.0, P##7 = 0.0

/* Requires b0..b7 to be in scope.                                         */
#define R8_ADD(P, a)                                                     \
    do {                                                                 \
        double av_ = (a);                                                \
        P##0 += av_ * b0;  P##1 += av_ * b1;                             \
        P##2 += av_ * b2;  P##3 += av_ * b3;                             \
        P##4 += av_ * b4;  P##5 += av_ * b5;                             \
        P##6 += av_ * b6;  P##7 += av_ * b7;                             \
    } while (0)

#define R8_STORE(p, P)                                                   \
    do {                                                                 \
        double *dp_ = (p);                                               \
        dp_[0] = P##0; dp_[1] = P##1; dp_[2] = P##2; dp_[3] = P##3;      \
        dp_[4] = P##4; dp_[5] = P##5; dp_[6] = P##6; dp_[7] = P##7;      \
    } while (0)


/*
 * C[m x n] = A[m x k] * B[k x n], row-major.
 * Load order of the accumulation in k is kept increasing, so results match
 * a naive implementation bit-for-bit (modulo possible FMA contraction).
 */
static void matmul(long m, long n, long k,
                   const double * restrict A,
                   const double * restrict B,
                   double * restrict C)
{
    long i, j, kk;
    const long m4 = (m / 4) * 4;
    const long n8 = (n / 8) * 8;

    for (i = 0; i < m4; i += 4) {
        const double *a0 = A + i * k;
        const double *a1 = a0 + k;
        const double *a2 = a1 + k;
        const double *a3 = a2 + k;
        double *c0 = C + i * n;
        double *c1 = c0 + n;
        double *c2 = c1 + n;
        double *c3 = c2 + n;

        for (j = 0; j < n8; j += 8) {
            double b0, b1, b2, b3, b4, b5, b6, b7;

            R8_INIT(x0);
            R8_INIT(x1);
            R8_INIT(x2);
            R8_INIT(x3);

            for (kk = 0; kk < k; ++kk) {
                const double *br = B + kk * n + j;
                b0 = br[0]; b1 = br[1]; b2 = br[2]; b3 = br[3];
                b4 = br[4]; b5 = br[5]; b6 = br[6]; b7 = br[7];
                R8_ADD(x0, a0[kk]);
                R8_ADD(x1, a1[kk]);
                R8_ADD(x2, a2[kk]);
                R8_ADD(x3, a3[kk]);
            }

            R8_STORE(c0 + j, x0);
            R8_STORE(c1 + j, x1);
            R8_STORE(c2 + j, x2);
            R8_STORE(c3 + j, x3);
        }

        /* remaining columns (fewer than 8) */
        for (; j < n; ++j) {
            double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
            for (kk = 0; kk < k; ++kk) {
                double b = B[kk * n + j];
                s0 += a0[kk] * b;
                s1 += a1[kk] * b;
                s2 += a2[kk] * b;
                s3 += a3[kk] * b;
            }
            c0[j] = s0;
            c1[j] = s1;
            c2[j] = s2;
            c3[j] = s3;
        }
    }

    /* remaining rows (fewer than 4) */
    for (; i < m; ++i) {
        const double *ai = A + i * k;
        double *ci = C + i * n;
        for (j = 0; j < n; ++j) {
            double s = 0.0;
            for (kk = 0; kk < k; ++kk) {
                s += ai[kk] * B[kk * n + j];
            }
            ci[j] = s;
        }
    }
}


void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    /* E = A * B : (ni x nk) * (nk x nj) */
    matmul(ni, nj, nk, A, B, E);

    /* F = C * D : (nj x nm) * (nm x nl) */
    matmul(nj, nl, nm, C, D, F);

    /* G = E * F : (ni x nj) * (nj x nl) */
    matmul(ni, nl, nj, E, F, G);
}
