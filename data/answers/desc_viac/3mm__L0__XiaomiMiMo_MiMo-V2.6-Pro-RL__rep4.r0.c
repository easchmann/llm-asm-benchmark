/*
 * mm3
 *
 *   E (ni x nj) = A (ni x nk) * B (nk x nj)
 *   F (nj x nl) = C (nj x nm) * D (nm x nl)
 *   G (ni x nl) = E (ni x nj) * F (nj x nl)
 *
 * All matrices are stored row-major: element (i, j) of an r x c matrix
 * is at index i*c + j.  E and F are used as scratch space, G is the
 * output.
 */

/* ------------------------------------------------------------------ */
/* Cache blocking parameters (see the analysis in `matmul` below).      */
/* ------------------------------------------------------------------ */
#define MM3_MC 32   /* rows    of a C block          */
#define MM3_NC 32   /* columns of a C block          */
#define MM3_KC 32   /* depth   of a k panel          */
#define MM3_MR 2    /* rows    of a register tile    */
#define MM3_NR 4    /* columns of a register tile    */

/* ------------------------------------------------------------------ */
/* Micro kernel for a full 2 x 4 register tile.                        */
/*   C(2 x 4) += A(2 x kcur) * B(kcur x 4)                             */
/*   C has stride ncnt, A has stride pa, B has stride ncnt.             */
/* The 8 accumulators are held in registers for the whole k loop, so    */
/* C is read/modified/written once per tile.                            */
/* ------------------------------------------------------------------ */
static void micro2x4(long kcur, long pa, long ncnt,
                     double * restrict Cp,
                     const double * restrict Ap,
                     const double * restrict Bp)
{
    double c00 = 0.0, c01 = 0.0, c02 = 0.0, c03 = 0.0;
    double c10 = 0.0, c11 = 0.0, c12 = 0.0, c13 = 0.0;

    const double * restrict a0 = Ap;
    const double * restrict a1 = Ap + pa;

    long t;

    for (t = 0; t < kcur; ++t) {
        const double * restrict bp = Bp + t * ncnt;
        double b0 = bp[0], b1 = bp[1], b2 = bp[2], b3 = bp[3];
        double x0 = a0[t];
        double x1 = a1[t];

        c00 += x0 * b0; c01 += x0 * b1; c02 += x0 * b2; c03 += x0 * b3;
        c10 += x1 * b0; c11 += x1 * b1; c12 += x1 * b2; c13 += x1 * b3;
    }

    {
        double * restrict d = Cp;
        d[0] += c00; d[1] += c01; d[2] += c02; d[3] += c03;
        d += ncnt;
        d[0] += c10; d[1] += c11; d[2] += c12; d[3] += c13;
    }
}

/* ------------------------------------------------------------------ */
/* Generic micro kernel used only on tile edges:                        */
/*   1 <= mr <= 4, 1 <= nr <= 4.                                        */
/*   C(mr x nr) += A(mr x kcur) * B(kcur x nr)                          */
/* ------------------------------------------------------------------ */
static void micro_edge(long mr, long nr, long kcur, long pa, long ncnt,
                       double * restrict Cp,
                       const double * restrict Ap,
                       const double * restrict Bp)
{
    double acc[4][4];
    long s, t, u;

    for (s = 0; s < 4; ++s)
        for (u = 0; u < 4; ++u)
            acc[s][u] = 0.0;

    for (t = 0; t < kcur; ++t) {
        const double * restrict bp = Bp + t * ncnt;
        for (s = 0; s < mr; ++s) {
            double a = Ap[s * pa + t];
            double * restrict ar = acc[s];
            for (u = 0; u < nr; ++u)
                ar[u] += a * bp[u];
        }
    }

    for (s = 0; s < mr; ++s) {
        double * restrict d = Cp + s * ncnt;
        const double * restrict ar = acc[s];
        for (u = 0; u < nr; ++u)
            d[u] += ar[u];
    }
}

/* ------------------------------------------------------------------ */
/* C (m x n) += A (m x p) * B (p x n)   -- actually C is zeroed first.  */
/* Standard cache blocked GEMM:                                         */
/*   - a C block (MC x NC) is zeroed once and then accumulated over      */
/*     the whole k dimension in KC sized panels,                          */
/*   - inside a panel the 2 x 4 register tiles stream B and A, keeping   */
/*     the accumulators in registers for the full panel.                  */
/* Summation over k is done in increasing order, exactly like a naive    */
/* triple loop (results are therefore not perturbed by the blocking).     */
/* ------------------------------------------------------------------ */
static void matmul(long m, long n, long p,
                   double * restrict Cp,
                   const double * restrict Ap,
                   const double * restrict Bp)
{
    long i, j, k;

    if (m <= 0 || n <= 0)
        return;

    /* Degenerate depth: the product is the zero matrix. */
    if (p <= 0) {
        for (i = 0; i < m; ++i) {
            double * restrict d = Cp + i * n;
            for (j = 0; j < n; ++j)
                d[j] = 0.0;
        }
        return;
    }

    /* Cheap special cases (also keep the reference addition order). */
    if (p == 1) {
        for (i = 0; i < m; ++i) {
            double a = Ap[i];
            double * restrict d = Cp + i * n;
            for (j = 0; j < n; ++j)
                d[j] = a * Bp[j];
        }
        return;
    }
    if (n == 1) {
        for (i = 0; i < m; ++i) {
            const double * restrict ar = Ap + i * p;
            double s = 0.0;
            for (k = 0; k < p; ++k)
                s += ar[k] * Bp[k];
            Cp[i] = s;
        }
        return;
    }
    if (m == 1) {
        double * restrict d = Cp;
        for (j = 0; j < n; ++j)
            d[j] = 0.0;
        for (k = 0; k < p; ++k) {
            double a = Ap[k];
            const double * restrict br = Bp + k * n;
            for (j = 0; j < n; ++j)
                d[j] += a * br[j];
        }
        return;
    }

    for (j = 0; j < n; j += MM3_NC) {
        long jb = (n - j) < MM3_NC ? (n - j) : MM3_NC;

        for (i = 0; i < m; i += MM3_MC) {
            long ib = (m - i) < MM3_MC ? (m - i) : MM3_MC;
            long a, b;

            /* Zero the current block of C; it stays live across the
               whole k loop below. */
            for (a = 0; a < ib; ++a) {
                double * restrict d = Cp + (i + a) * n + j;
                for (b = 0; b < jb; ++b)
                    d[b] = 0.0;
            }

            for (k = 0; k < p; k += MM3_KC) {
                long kb = (p - k) < MM3_KC ? (p - k) : MM3_KC;

                /* Full row tiles (MM3_MR rows). */
                for (a = 0; a + MM3_MR <= ib; a += MM3_MR) {

                    /* Full column tiles. */
                    for (b = 0; b + MM3_NR <= jb; b += MM3_NR) {
                        micro2x4(kb, p, n,
                                 Cp + (i + a) * n + j + b,
                                 Ap + (i + a) * p + k,
                                 Bp + k * n + j + b);
                    }
                    /* Right hand side columns. */
                    if (b < jb) {
                        micro_edge(MM3_MR, jb - b, kb, p, n,
                                   Cp + (i + a) * n + j + b,
                                   Ap + (i + a) * p + k,
                                   Bp + k * n + j + b);
                    }
                }

                /* Remaining rows. */
                if (a < ib) {
                    long mr = ib - a;

                    for (b = 0; b + MM3_NR <= jb; b += MM3_NR) {
                        micro_edge(mr, MM3_NR, kb, p, n,
                                   Cp + (i + a) * n + j + b,
                                   Ap + (i + a) * p + k,
                                   Bp + k * n + j + b);
                    }
                    if (b < jb) {
                        micro_edge(mr, jb - b, kb, p, n,
                                   Cp + (i + a) * n + j + b,
                                   Ap + (i + a) * p + k,
                                   Bp + k * n + j + b);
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
    /* E (ni x nj) = A (ni x nk) * B (nk x nj) */
    matmul(ni, nj, nk, E, A, B);

    /* F (nj x nl) = C (nj x nm) * D (nm x nl) */
    matmul(nj, nl, nm, F, C, D);

    /* G (ni x nl) = E (ni x nj) * F (nj x nl) */
    matmul(ni, nl, nj, G, E, F);
}
