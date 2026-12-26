#include <math.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
{
    long i, j, k, l;

    /* tmp[i][j] = alpha * (A B)[i][j]
       A is ni x nk, B is nk x nj, both row-major.
       Loop order i, k, j gives efficient accumulation over rows. */
    for (i = 0; i < ni; i++) {
        const double *Arow = A + i * nk;
        double *TmpRow = tmp + i * nj;

        /* Zero the row, then accumulate rank-1 contributions of A[i][k] * B[k][:] */
        for (j = 0; j < nj; j++) {
            TmpRow[j] = 0.0;
        }
        for (k = 0; k < nk; k++) {
            const double a = Arow[k];
            const double *Brow = B + k * nj;
            if (a != 0.0) {
                for (j = 0; j < nj; j++) {
                    TmpRow[j] += a * Brow[j];
                }
            }
        }

        /* Apply alpha to the row: tmp[i][:] *= alpha */
        for (j = 0; j < nj; j++) {
            TmpRow[j] *= alpha;
        }
    }

    /* D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
       tmp is ni x nj, C is nj x nl, D is ni x nl, all row-major. */
    for (i = 0; i < ni; i++) {
        const double *TmpRow = tmp + i * nj;
        double *Drow = D + i * nl;

        /* Scale existing D row by beta first */
        for (l = 0; l < nl; l++) {
            Drow[l] *= beta;
        }

        /* Accumulate rank-1 contributions tmp[i][j] * C[j][:] */
        for (j = 0; j < nj; j++) {
            const double t = TmpRow[j];
            const double *Crow = C + j * nl;
            if (t != 0.0) {
                for (l = 0; l < nl; l++) {
                    Drow[l] += t * Crow[l];
                }
            }
        }
    }
}
