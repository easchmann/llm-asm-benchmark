#include "check.h"

void fwd_bwd_apply(const double *w, double *g, const double *M, long cols, double *h, const double *z, long rows);
void ref_fwd_bwd_apply(const double *w, double *g, const double *M, long cols, double *h, const double *z, long rows);

static const long SIZES[][2] = {{1, 1}, {7, 13}, {13, 7}, {300, 517}};

int main(void)
{
    for (unsigned q = 0; q < sizeof SIZES / sizeof *SIZES; q++) {
        long rows = SIZES[q][0], cols = SIZES[q][1];
        unsigned seed = 13000 + q;
        char label[48];
        snprintf(label, sizeof label, "%ldx%ld", rows, cols);
        begin(label);

        double *M = vec(rows * cols), *w = vec(cols), *z = vec(rows), *g = vec(rows), *h = vec(cols);
        fill(M, rows * cols, &seed);
        fill(w, cols, &seed);
        fill(z, rows, &seed);
        fill(g, rows, &seed);
        fill(h, cols, &seed);
        double *M0 = copy(M, rows * cols), *w0 = copy(w, cols), *z0 = copy(z, rows);
        double *g_ref = copy(g, rows), *h_ref = copy(h, cols);

        ref_fwd_bwd_apply(w0, g_ref, M0, cols, h_ref, z0, rows);
        ABI_CALL(fwd_bwd_apply, w, g, M, cols, h, z, rows);
        expect_abi();

        expect_close("g", g, g_ref, rows);
        expect_close("h", h, h_ref, cols);
        expect_unchanged("M", M, M0, rows * cols);
        expect_unchanged("w", w, w0, cols);
        expect_unchanged("z", z, z0, rows);
        expect_guards("M", M, rows * cols);
        expect_guards("w", w, cols);
        expect_guards("z", z, rows);
        expect_guards("g", g, rows);
        expect_guards("h", h, cols);
        end();

        vec_free(M); vec_free(w); vec_free(z); vec_free(g); vec_free(h);
        vec_free(M0); vec_free(w0); vec_free(z0); vec_free(g_ref); vec_free(h_ref);
    }
    return failed_sizes;
}
