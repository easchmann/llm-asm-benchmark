#include "check.h"

void tri_left_apply(double *X, long cols, const double *L, double factor, long dim);
void ref_tri_left_apply(double *X, long cols, const double *L, double factor, long dim);

static const long SIZES[][2] = {{1, 1}, {5, 7}, {7, 5}, {40, 30}};

int main(void)
{
    for (unsigned q = 0; q < sizeof SIZES / sizeof *SIZES; q++) {
        long dim = SIZES[q][0], cols = SIZES[q][1];
        double factor = 1.5 + q;
        unsigned seed = 19600 + q;
        char label[48];
        snprintf(label, sizeof label, "%ldx%ld", dim, cols);
        begin(label);

        double *L = vec(dim * dim), *X = vec(dim * cols);
        fill(L, dim * dim, &seed);
        fill(X, dim * cols, &seed);
        double *L0 = copy(L, dim * dim), *X_ref = copy(X, dim * cols);

        ref_tri_left_apply(X_ref, cols, L0, factor, dim);
        ABI_CALL(tri_left_apply, X, cols, L, factor, dim);
        expect_abi();

        expect_close("X", X, X_ref, dim * cols);
        expect_unchanged("L", L, L0, dim * dim);
        expect_guards("L", L, dim * dim);
        expect_guards("X", X, dim * cols);
        end();

        vec_free(L); vec_free(X); vec_free(L0); vec_free(X_ref);
    }
    return failed_sizes;
}
