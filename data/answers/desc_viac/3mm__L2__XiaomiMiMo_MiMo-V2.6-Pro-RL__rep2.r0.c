/*
 * G = (A * B) * (C * D)
 *
 *   A : ni x nk   B : nk x nj      ->  E = A * B : ni x nj
 *   C : nj x nm   D : nm x nl      ->  F = C * D : nj x nl
 *   G = E * F     : ni x nl
 *
 * Every matrix is stored row-major: element (r, c) of a matrix with 'nc'
 * columns lives at index r * nc + c.  E and F act as scratch storage for the
 * two intermediate products (their final contents are not checked), G is the
 * output only.
 *
 * Strategy: run a cache blocked matrix multiplication three times.
 *   - Tiles RBLOCK x CBLOCK of the output live in L1 while the corresponding
 *     rows of the right operand are streamed through it.
 *   - The innermost loop is a contiguous AXPY-like loop, which gcc
 *     auto-vectorises without any intrinsics.
 *   - Four rows of the result are accumulated together (the row of the right
 *     operand is then reused from registers), which also gives the CPU plenty
 *     of independent work.
 *   - Every element is accumulated in ascending index order, exactly like a
 *     naive triple loop, so the rounding behaviour is the natural one.
 */

/* RBLOCK * CBLOCK doubles = 16 KiB, i.e. one extra output tile fits in L1. */
#define RBLOCK 32
#define CBLOCK 64

/*
 * C(m x n) = A(m x k) * B(k x n).
 * All three matrices are row-major with their natural row widths, so
 * A has stride k, B and C have stride n.
 */
static void matmul(const double * restrict A,
                   const double * restrict B,
                   double * restrict C,
                   long m, long k, long n)
{
    long i0, j0, p, ii, j;
    long in, jn;

    for (i0 = 0; i0 < m; i0 += RBLOCK) {
        in = m - i0;
        if (in > RBLOCK) in = RBLOCK;

        for (j0 = 0; j0 < n; j0 += CBLOCK) {
            jn = n - j0;
            if (jn > CBLOCK) jn = CBLOCK;

            /* clear the (in x jn) output tile */
            for (ii = 0; ii < in; ++ii) {
                double *crow = C + (i0 + ii) * n + j0;
                for (j = 0; j < jn; ++j) crow[j] = 0.0;
            }

            /* accumulate A * B into the tile */
            for (p = 0; p < k; ++p) {
                const double *brow = B + p * n + j0;

                /* four rows of C per pass */
                for (ii = 0; ii + 3 < in; ii += 4) {
                    const double *arow = A + (i0 + ii) * k + p;
                    double a0 = arow[0];
                    double a1 = arow[k];
                    double a2 = arow[2 * k];
                    double a3 = arow[3 * k];
                    double *c0 = C + (i0 + ii) * n + j0;
                    double *c1 = c0 + n;
                    double *c2 = c1 + n;
                    double *c3 = c2 + n;

                    for (j = 0; j < jn; ++j) {
                        double b = brow[j];
                        c0[j] += a0 * b;
                        c1[j] += a1 * b;
                        c2[j] += a2 * b;
                        c3[j] += a3 * b;
                    }
                }

                /* remaining rows */
                for (; ii < in; ++ii) {
                    double a = A[(i0 + ii) * k + p];
                    double *crow = C + (i0 + ii) * n + j0;
                    for (j = 0; j < jn; ++j) crow[j] += a * brow[j];
                }
            }
        }
    }
}

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    /* E = A * B : (ni x nk) * (nk x nj) = ni x nj */
    matmul(A, B, E, ni, nk, nj);

    /* F = C * D : (nj x nm) * (nm x nl) = nj x nl */
    matmul(C, D, F, nj, nm, nl);

    /* G = E * F : (ni x nj) * (nj x nl) = ni x nl */
    matmul(E, F, G, ni, nj, nl);
}
