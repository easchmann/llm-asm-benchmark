/*
 * G = (A * B) * (C * D)
 *
 *   A : ni x nk,  B : nk x nj   ->  E : ni x nj
 *   C : nj x nm,  D : nm x nl   ->  F : nj x nl
 *   E : ni x nj,  F : nj x nl   ->  G : ni x nl
 *
 * All matrices are stored row-major; E and F are used as scratch space.
 *
 * The implementation is a cache blocked, register accumulating general
 * matrix-matrix multiply.  The inner loops work on a 2 x 8 tile of the
 * output whose 16 accumulators stay in registers for the whole k loop,
 * so the output tile is only read/written once per k block.
 */

#define MR   2      /* rows of the main micro tile        */
#define NR   8      /* columns of the main micro tile     */
#define MC  32      /* rows of the blocked C panel        */
#define NC 128      /* columns of the blocked C panel     */
#define KC 128      /* rows of the blocked B panel        */

/* ------------------------------------------------------------------ *
 *  C(2 x 8) += A(2 x K) * B(K x 8)
 * ------------------------------------------------------------------ */
static inline void mm_2x8(long K,
                          double * restrict C, long ldc,
                          const double * restrict A, long lda,
                          const double * restrict B, long ldb)
{
    double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
    double s4 = 0.0, s5 = 0.0, s6 = 0.0, s7 = 0.0;
    double t0 = 0.0, t1 = 0.0, t2 = 0.0, t3 = 0.0;
    double t4 = 0.0, t5 = 0.0, t6 = 0.0, t7 = 0.0;
    long k;

    for (k = 0; k < K; ++k) {
        const double *bk = B + k * ldb;
        const double a0 = A[k];
        const double a1 = A[k + lda];

        s0 += a0 * bk[0];
        s1 += a0 * bk[1];
        s2 += a0 * bk[2];
        s3 += a0 * bk[3];
        s4 += a0 * bk[4];
        s5 += a0 * bk[5];
        s6 += a0 * bk[6];
        s7 += a0 * bk[7];

        t0 += a1 * bk[0];
        t1 += a1 * bk[1];
        t2 += a1 * bk[2];
        t3 += a1 * bk[3];
        t4 += a1 * bk[4];
        t5 += a1 * bk[5];
        t6 += a1 * bk[6];
        t7 += a1 * bk[7];
    }

    C[0] += s0;
    C[1] += s1;
    C[2] += s2;
    C[3] += s3;
    C[4] += s4;
    C[5] += s5;
    C[6] += s6;
    C[7] += s7;
    C += ldc;
    C[0] += t0;
    C[1] += t1;
    C[2] += t2;
    C[3] += t3;
    C[4] += t4;
    C[5] += t5;
    C[6] += t6;
    C[7] += t7;
}

/* ------------------------------------------------------------------ *
 *  C(1 x 8) += A(1 x K) * B(K x 8)     (odd row handling)
 * ------------------------------------------------------------------ */
static inline void mm_1x8(long K,
                          double * restrict C,
                          const double * restrict A, long lda,
                          const double * restrict B, long ldb)
{
    double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
    double s4 = 0.0, s5 = 0.0, s6 = 0.0, s7 = 0.0;
    long k;

    for (k = 0; k < K; ++k) {
        const double *bk = B + k * ldb;
        const double a = A[k];

        s0 += a * bk[0];
        s1 += a * bk[1];
        s2 += a * bk[2];
        s3 += a * bk[3];
        s4 += a * bk[4];
        s5 += a * bk[5];
        s6 += a * bk[6];
        s7 += a * bk[7];
    }

    C[0] += s0;
    C[1] += s1;
    C[2] += s2;
    C[3] += s3;
    C[4] += s4;
    C[5] += s5;
    C[6] += s6;
    C[7] += s7;
    (void)lda;
}

/* ------------------------------------------------------------------ *
 *  C(r x c) += A(r x K) * B(K x c)     (edges: r <= 2, c <= 7)
 * ------------------------------------------------------------------ */
static inline void mm_edge(long K, long r, long c,
                           double * restrict C, long ldc,
                           const double * restrict A, long lda,
                           const double * restrict B, long ldb)
{
    double acc[2][8];
    long i, j, k;

    for (i = 0; i < r; ++i) {
        double *ci    = C + i * ldc;
        const double *ai = A + i * lda;

        for (j = 0; j < c; ++j) acc[i][j] = 0.0;

        for (k = 0; k < K; ++k) {
            const double a = ai[k];
            const double *bk = B + k * ldb;
            for (j = 0; j < c; ++j) acc[i][j] += a * bk[j];
        }

        for (j = 0; j < c; ++j) ci[j] += acc[i][j];
    }
}

/* ------------------------------------------------------------------ *
 *  C(M x N) = A(M x K) * B(K x N)      (row major)
 * ------------------------------------------------------------------ */
static void gemm(long M, long N, long K,
                 double * restrict C,
                 const double * restrict A,
                 const double * restrict B)
{
    long i, j, i0, j0, k0, i1, j1, k1, kd;

    /* The inner loops accumulate in place, so clear the output first. */
    for (i = 0; i < M; ++i) {
        double *c = C + i * N;
        for (j = 0; j < N; ++j) c[j] = 0.0;
    }

    for (j0 = 0; j0 < N; j0 += NC) {
        j1 = j0 + NC < N ? j0 + NC : N;

        for (k0 = 0; k0 < K; k0 += KC) {
            k1 = k0 + KC < K ? k0 + KC : K;
            kd = k1 - k0;

            for (i0 = 0; i0 < M; i0 += MC) {
                i1 = i0 + MC < M ? i0 + MC : M;

                for (i = i0; i + MR <= i1; i += MR) {
                    for (j = j0; j + NR <= j1; j += NR) {
                        mm_2x8(kd,
                               C + i * N + j, N,
                               A + i * K + k0, K,
                               B + k0 * N + j, N);
                    }
                    if (j < j1) {
                        mm_edge(kd, MR, j1 - j,
                                C + i * N + j, N,
                                A + i * K + k0, K,
                                B + k0 * N + j, N);
                    }
                }

                if (i < i1) {                       /* at most one odd row */
                    for (j = j0; j + NR <= j1; j += NR) {
                        mm_1x8(kd,
                               C + i * N + j,
                               A + i * K + k0, K,
                               B + k0 * N + j, N);
                    }
                    if (j < j1) {
                        mm_edge(kd, 1, j1 - j,
                                C + i * N + j, N,
                                A + i * K + k0, K,
                                B + k0 * N + j, N);
                    }
                }
            }
        }
    }
}

/* ------------------------------------------------------------------ */
void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    /* E = A * B */
    gemm(ni, nj, nk, E, A, B);

    /* F = C * D */
    gemm(nj, nl, nm, F, C, D);

    /* G = E * F */
    gemm(ni, nl, nj, G, E, F);
}
