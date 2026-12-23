/*
 * mm3.c
 *
 *   G = (A * B) * (C * D)
 *
 *   A : ni x nk,  B : nk x nj   ->  E = A * B : ni x nj
 *   C : nj x nm,  D : nm x nl   ->  F = C * D : nj x nl
 *   E : ni x nj,  F : nj x nl   ->  G = E * F : ni x nl
 *
 * All matrices are stored row-major: element (i, j) of a matrix with c
 * columns is at index i*c + j.  E and F are used only as scratch (their
 * results are consumed immediately); G is completely overwritten.
 */

/*
 * out (n x m) = lhs (n x k) * rhs (k x m),  row-major.
 *
 * Every element of out is produced by a single running sum that is updated
 * p = 0, 1, ..., k-1 in that order, so the arithmetic (and hence rounding)
 * is identical to the plain triple loop.  The loop nest is blocked over the
 * output so that a column panel of rhs and a slice of out remain cache
 * resident while the k terms of a dot product are reduced in registers.
 */
static void gemm(double * restrict out,
                 const double * restrict lhs,
                 const double * restrict rhs,
                 long n, long k, long m)
{
    const long JB = 64;      /* output columns per tile */
    const long IB = 32;      /* output rows    per tile */

    for (long jj = 0; jj < m; jj += JB) {
        long je = jj + JB;
        if (je > m) je = m;
        long jb = je - jj;                   /* columns of this tile */

        for (long ii = 0; ii < n; ii += IB) {
            long ie = ii + IB;
            if (ie > n) ie = n;

            for (long i = ii; i < ie; i++) {
                double *orow = out + i * m + jj;
                const double *arow = lhs + i * k;
                long j = 0;

                /* main part: 8 accumulators in registers */
                for (; j + 8 <= jb; j += 8) {
                    double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
                    double s4 = 0.0, s5 = 0.0, s6 = 0.0, s7 = 0.0;
                    const double *bcol = rhs + jj + j;

                    for (long p = 0; p < k; p++) {
                        double a = arow[p];
                        const double *br = bcol + p * m;
                        s0 += a * br[0];
                        s1 += a * br[1];
                        s2 += a * br[2];
                        s3 += a * br[3];
                        s4 += a * br[4];
                        s5 += a * br[5];
                        s6 += a * br[6];
                        s7 += a * br[7];
                    }

                    orow[j + 0] = s0;
                    orow[j + 1] = s1;
                    orow[j + 2] = s2;
                    orow[j + 3] = s3;
                    orow[j + 4] = s4;
                    orow[j + 5] = s5;
                    orow[j + 6] = s6;
                    orow[j + 7] = s7;
                }

                /* tail columns */
                for (; j < jb; j++) {
                    double s = 0.0;
                    for (long p = 0; p < k; p++)
                        s += arow[p] * rhs[p * m + jj + j];
                    orow[j] = s;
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
    gemm(E, A, B, ni, nk, nj);   /* E = A * B : ni x nj */
    gemm(F, C, D, nj, nm, nl);   /* F = C * D : nj x nl */
    gemm(G, E, F, ni, nj, nl);   /* G = E * F : ni x nl */
}
