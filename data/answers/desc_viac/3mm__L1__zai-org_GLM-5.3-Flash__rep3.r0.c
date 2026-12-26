#include <math.h>

/* Multiply ni x nk matrix A by nk x nj matrix B into ni x nj matrix C. */
static void mm_mult(long ni, long nj, long nk,
                    const double *A, const double *B, double *C)
{
    /* Zero C */
    for (long i = 0; i < ni; i++) {
        double *crow = C + i * nj;
        for (long j = 0; j < nj; j++)
            crow[j] = 0.0;
    }

    /* i-k-j loop order: streams over B row-wise, good locality for C */
    for (long i = 0; i < ni; i++) {
        const double *arow = A + i * nk;
        double *crow = C + i * nj;
        for (long k = 0; k < nk; k++) {
            double a = arow[k];
            if (a == 0.0)
                continue;
            const double *brow = B + k * nj;
            for (long j = 0; j < nj; j++)
                crow[j] += a * brow[j];
        }
    }
}

/* Multiply ni x nk matrix A by nk x nj matrix B using blocking,
   accumulating into a small packed buffer per block row. */
static void mm_mult_blocked(long ni, long nj, long nk,
                            const double *A, const double *B, double *C)
{
#define BLK 64L
    double acc[BLK];

    /* Zero C */
    for (long i = 0; i < ni; i++) {
        double *crow = C + i * nj;
        for (long j = 0; j < nj; j++)
            crow[j] = 0.0;
    }

    for (long jj = 0; jj < nj; jj += BLK) {
        long jmax = jj + BLK;
        if (jmax > nj)
            jmax = nj;
        long jw = jmax - jj;

        for (long i = 0; i < ni; i++) {
            const double *arow = A + i * nk;
            double *crow = C + i * nj;

            /* Initialize accumulator for this block of columns */
            for (long u = 0; u < jw; u++)
                acc[u] = 0.0;

            for (long k = 0; k < nk; k++) {
                double a = arow[k];
                if (a == 0.0)
                    continue;
                const double *brow = B + k * nj + jj;
                for (long u = 0; u < jw; u++)
                    acc[u] += a * brow[u];
            }

            for (long u = 0; u < jw; u++)
                crow[jj + u] = acc[u];
        }
    }
#undef BLK
}

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    /* E := A * B  (ni x nk by nk x nj) */
    mm_mult_blocked(ni, nj, nk, A, B, E);

    /* F := C * D  (nj x nm by nm x nl) */
    mm_mult_blocked(nj, nl, nm, C, D, F);

    /* G := E * F  (ni x nj by nj x nl) */
    mm_mult_blocked(ni, nl, nj, E, F, G);
}
