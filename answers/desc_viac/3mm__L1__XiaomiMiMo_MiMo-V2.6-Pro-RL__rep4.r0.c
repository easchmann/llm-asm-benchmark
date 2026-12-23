/*
 * mm3 -- chained matrix products:
 *
 *     E = A * B    A: ni x nk,  B: nk x nj,  E: ni x nj
 *     F = C * D    C: nj x nm,  D: nm x nl,  F: nj x nl
 *     G = E * F    E: ni x nj,  F: nj x nl,  G: ni x nl
 *
 * All matrices are stored row-major: element (i, j) of a matrix with `c`
 * columns is at index i*c + j.  E and F are scratch space, G is the only
 * output and is completely overwritten.
 *
 * Every product is evaluated with the same cache-blocked kernel:
 *
 *   - the result tile (MB x NB doubles) is cleared and then accumulated over
 *     the inner dimension in blocks of KB, so the tile stays cache resident
 *     while it is being accumulated;
 *   - the inner most loop multiplies a 4 rows x 2 columns block at a time,
 *     so the eight accumulators can live in registers and a single k step
 *     does eight multiply-adds with six loads.
 *
 * Stragglers (partial row groups, a single leftover column and the last
 * rows) are handled by compact scalar kernels.
 */

/* Cache block sizes.
 *   result tile : MB x NB = 32 x 64 doubles = 16 KiB   (L1)
 *   X tile      : MB x KB = 32 x 64 doubles = 16 KiB   (L1)
 *   Y tile      : KB x NB = 64 x 64 doubles = 32 KiB   (L2)
 */
#define MB 32
#define NB 64
#define KB 64

/*
 * Z(i0:i1, j0:j1) += X(i0:i1, k0:k1) * Y(k0:k1, j0:j1)
 *
 * X is m x n (row stride n), Y is n x p (row stride p), Z is m x p
 * (row stride p); indices i, j, k used here are global matrix indices.
 * The caller accumulates the k dimension in KB blocks into the same tile.
 */
static void mm_tile(long n, long p,
                    const double * restrict X,
                    const double * restrict Y,
                    double * restrict Z,
                    long i0, long i1,
                    long j0, long j1,
                    long k0, long k1)
{
    long i, j, k;
    long iend = i0 + ((i1 - i0) / 4) * 4;   /* end of the 4-row bands      */
    long jend = j0 + ((j1 - j0) / 2) * 2;   /* end of the 2-column bands   */
    long ncol = j1 - j0;                    /* columns inside this tile    */

    /* ---- main body: 4 rows x 2 columns per iteration -------------------- */
    for (i = i0; i < iend; i += 4) {
        const double *x0 = X + i * n;
        const double *x1 = x0 + n;
        const double *x2 = x1 + n;
        const double *x3 = x2 + n;

        double *z0 = Z + i * p;
        double *z1 = z0 + p;
        double *z2 = z1 + p;
        double *z3 = z2 + p;

        for (j = j0; j < jend; j += 2) {
            double c00 = 0.0, c01 = 0.0;
            double c10 = 0.0, c11 = 0.0;
            double c20 = 0.0, c21 = 0.0;
            double c30 = 0.0, c31 = 0.0;

            for (k = k0; k < k1; ++k) {
                double a0 = x0[k], a1 = x1[k], a2 = x2[k], a3 = x3[k];
                const double *b = Y + k * p + j;
                double b0 = b[0], b1 = b[1];

                c00 += a0 * b0;  c01 += a0 * b1;
                c10 += a1 * b0;  c11 += a1 * b1;
                c20 += a2 * b0;  c21 += a2 * b1;
                c30 += a3 * b0;  c31 += a3 * b1;
            }

            z0[j] += c00;  z0[j + 1] += c01;
            z1[j] += c10;  z1[j + 1] += c11;
            z2[j] += c20;  z2[j + 1] += c21;
            z3[j] += c30;  z3[j + 1] += c31;
        }

        /* single leftover column, if any */
        for (j = jend; j < j1; ++j) {
            double c0 = 0.0, c1 = 0.0, c2 = 0.0, c3 = 0.0;

            for (k = k0; k < k1; ++k) {
                double b0 = Y[k * p + j];
                c0 += x0[k] * b0;
                c1 += x1[k] * b0;
                c2 += x2[k] * b0;
                c3 += x3[k] * b0;
            }

            z0[j] += c0;
            z1[j] += c1;
            z2[j] += c2;
            z3[j] += c3;
        }
    }

    /* ---- leftover rows: a whole row of Z at a time ---------------------- */
    for (i = iend; i < i1; ++i) {
        const double *x0 = X + i * n;
        double *z0 = Z + i * p + j0;

        for (k = k0; k < k1; ++k) {
            double a = x0[k];
            const double *b = Y + k * p + j0;
            for (j = 0; j < ncol; ++j)
                z0[j] += a * b[j];
        }
    }
}

/*
 * Z = X * Y, where X is m x n, Y is n x p and Z is m x p (row major).
 * Z is fully written.
 */
static void multiply(long m, long n, long p,
                     const double * restrict X,
                     const double * restrict Y,
                     double * restrict Z)
{
    long i0, i1, j0, j1, k0, k1;

    for (i0 = 0; i0 < m; i0 += MB) {
        i1 = i0 + MB;
        if (i1 > m) i1 = m;

        for (j0 = 0; j0 < p; j0 += NB) {
            long i, j, ncol;

            j1 = j0 + NB;
            if (j1 > p) j1 = p;
            ncol = j1 - j0;

            /* clear the result tile before accumulating over k */
            for (i = i0; i < i1; ++i) {
                double *z = Z + i * p + j0;
                for (j = 0; j < ncol; ++j)
                    z[j] = 0.0;
            }

            for (k0 = 0; k0 < n; k0 += KB) {
                k1 = k0 + KB;
                if (k1 > n) k1 = n;
                mm_tile(n, p, X, Y, Z, i0, i1, j0, j1, k0, k1);
            }
        }
    }
}

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    /* E = A * B :  (ni x nk) * (nk x nj) -> ni x nj */
    multiply(ni, nk, nj, A, B, E);

    /* F = C * D :  (nj x nm) * (nm x nl) -> nj x nl */
    multiply(nj, nm, nl, C, D, F);

    /* G = E * F :  (ni x nj) * (nj x nl) -> ni x nl */
    multiply(ni, nj, nl, E, F, G);
}
