#include "check.h"

void blend_product(double *P, const double *U, double s, const double *V, long rows, double t, long cols, long inner);
void ref_blend_product(double *P, const double *U, double s, const double *V, long rows, double t, long cols, long inner);

static const long SIZES[][3] = {{1, 1, 1}, {3, 5, 7}, {7, 5, 3}, {40, 50, 30}};

int main(void)
{
    for (unsigned q = 0; q < sizeof SIZES / sizeof *SIZES; q++) {
        long rows = SIZES[q][0], cols = SIZES[q][1], inner = SIZES[q][2];
        double s = 1.5 + q, t = -0.75 + 0.5 * q;
        unsigned seed = 15000 + q;
        char label[48];
        snprintf(label, sizeof label, "%ldx%ldx%ld", rows, cols, inner);
        begin(label);

        double *P = vec(rows * cols), *U = vec(rows * inner), *V = vec(inner * cols);
        fill(P, rows * cols, &seed);
        fill(U, rows * inner, &seed);
        fill(V, inner * cols, &seed);
        double *U0 = copy(U, rows * inner), *V0 = copy(V, inner * cols), *P_ref = copy(P, rows * cols);

        ref_blend_product(P_ref, U0, s, V0, rows, t, cols, inner);
        ABI_CALL(blend_product, P, U, s, V, rows, t, cols, inner);
        expect_abi();

        expect_close("P", P, P_ref, rows * cols);
        expect_unchanged("U", U, U0, rows * inner);
        expect_unchanged("V", V, V0, inner * cols);
        expect_guards("P", P, rows * cols);
        expect_guards("U", U, rows * inner);
        expect_guards("V", V, inner * cols);
        end();

        vec_free(P); vec_free(U); vec_free(V);
        vec_free(U0); vec_free(V0); vec_free(P_ref);
    }
    return failed_sizes;
}
