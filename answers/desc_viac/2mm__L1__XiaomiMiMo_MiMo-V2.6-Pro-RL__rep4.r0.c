/*
 *  mm2 :   D <- beta * D + (alpha * (A * B)) * C
 *
 *  Row-major layouts:
 *      A   : ni x nk          B   : nk x nj          C   : nj x nl
 *      tmp : ni x nj          D   : ni x nl (input + output)
 *
 *  Method: cache blocked kernels.  The inner kernel is a rank-1 update
 *          r += a * v , written with a 4x unrolled loop so that gcc emits
 *          vector code for it.  The blocking never reorders the summation
 *          over k for a given output element (k always grows inside one
 *          single accumulator), so the values produced match the straight
 *          forward triple loop formula (up to FMA contraction).
 */

/* accumulator tile: 32 * 128 doubles = 32 KB, i.e. about one L1 data cache */
#define ACC_IT 32
#define ACC_JT 128
#define ACC_N  (ACC_IT * ACC_JT)

/* rows of the tile: keep an it * d block of the "A-like" matrix in cache   */
static long pick_it(long d)
{
    long t;

    if (d < 1)
        return 1;
    t = 32768L / d;                 /* ~256 KB worth of doubles           */
    if (t > ACC_IT) t = ACC_IT;
    if (t < 1) t = 1;
    return t;
}

/* columns of the tile: keep a d * jt block of the "B-like" matrix in cache */
static long pick_jt(long d, long it)
{
    long t;

    if (d < 1) {
        t = ACC_JT;
    } else {
        t = 32768L / d;
        if (t > ACC_JT) t = ACC_JT;
    }
    if (it < 1) it = 1;
    if (t > ACC_N / it) t = ACC_N / it;   /* accumulator stays in L1      */
    if (t < 1) t = 1;
    return t;
}

/* r[0..n) += a * v[0..n)                                                  */
static inline void acc_axpy(double *restrict r, const double *restrict v,
                            long n, double a)
{
    long j = 0;

    for (; j + 4 <= n; j += 4) {
        r[j + 0] += a * v[j + 0];
        r[j + 1] += a * v[j + 1];
        r[j + 2] += a * v[j + 2];
        r[j + 3] += a * v[j + 3];
    }
    for (; j < n; ++j)
        r[j] += a * v[j];
}

/* tmp = alpha * (A * B)                                                   */
static void stage_ab(long ni, long nj, long nk, double alpha,
                     double *restrict tmp,
                     const double *restrict A,
                     const double *restrict B)
{
    const long it = pick_it(nk);
    const long jt = pick_jt(nk, it);
    double acc[ACC_N];        /* accumulator tile                          */
    double a[ACC_IT];         /* A[i0..i0+it][k]                           */
    long i0, j0, i, k;

    for (i0 = 0; i0 < ni; i0 += it) {
        const long itile = (ni - i0 < it) ? (ni - i0) : it;
        const long arow = i0 * nk;
        const long trow = i0 * nj;

        for (j0 = 0; j0 < nj; j0 += jt) {
            const long jtile = (nj - j0 < jt) ? (nj - j0) : jt;

            for (i = 0; i < itile * jtile; ++i)
                acc[i] = 0.0;

            for (k = 0; k < nk; ++k) {
                const double *restrict brow = B + k * nj + j0;

                for (i = 0; i < itile; ++i)
                    a[i] = A[arow + i * nk + k];

                for (i = 0; i < itile; ++i)
                    acc_axpy(acc + i * jtile, brow, jtile, a[i]);
            }

            for (i = 0; i < itile; ++i) {
                double *restrict trowp = tmp + trow + i * nj + j0;
                const double *restrict rp = acc + i * jtile;
                long j;

                for (j = 0; j < jtile; ++j)
                    trowp[j] = alpha * rp[j];
            }
        }
    }
}

/* D = beta * D + tmp * C                                                  */
static void stage_cd(long ni, long nj, long nl, double beta,
                     double *restrict D,
                     const double *restrict tmp,
                     const double *restrict C)
{
    const long it = pick_it(nj);
    const long jt = pick_jt(nj, it);
    double acc[ACC_N];        /* accumulator tile                          */
    double t[ACC_IT];         /* tmp[i0..i0+it][k]                         */
    long i0, j0, i, k;

    for (i0 = 0; i0 < ni; i0 += it) {
        const long itile = (ni - i0 < it) ? (ni - i0) : it;
        const long trow = i0 * nj;

        for (j0 = 0; j0 < nl; j0 += jt) {
            const long jtile = (nl - j0 < jt) ? (nl - j0) : jt;

            for (i = 0; i < itile * jtile; ++i)
                acc[i] = 0.0;

            for (k = 0; k < nj; ++k) {
                const double *restrict crow = C + k * nl + j0;

                for (i = 0; i < itile; ++i)
                    t[i] = tmp[trow + i * nj + k];

                for (i = 0; i < itile; ++i)
                    acc_axpy(acc + i * jtile, crow, jtile, t[i]);
            }

            for (i = 0; i < itile; ++i) {
                const double *restrict rp = acc + i * jtile;
                double *restrict dr = D + (i0 + i) * nl + j0;
                long j;

                for (j = 0; j < jtile; ++j)
                    dr[j] = beta * dr[j] + rp[j];
            }
        }
    }
}

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp, const double *A, const double *B,
         const double *C, double *D)
{
    stage_ab(ni, nj, nk, alpha, tmp, A, B);
    stage_cd(ni, nj, nl, beta, D, tmp, C);
}
