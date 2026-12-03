#include "check.h"

void avg3_sweeps(double *w, long reps, double *u, long len);
void ref_avg3_sweeps(double *w, long reps, double *u, long len);

static const long SIZES[][2] = {{1, 3}, {2, 7}, {3, 64}, {5, 500}};

int main(void)
{
    for (unsigned q = 0; q < sizeof SIZES / sizeof *SIZES; q++) {
        long reps = SIZES[q][0], len = SIZES[q][1];
        unsigned seed = 19700 + q;
        char label[48];
        snprintf(label, sizeof label, "r%ld_len%ld", reps, len);
        begin(label);

        double *u = vec(len), *w = vec(len);
        fill(u, len, &seed);
        fill(w, len, &seed);
        double *u_ref = copy(u, len), *w_ref = copy(w, len);

        ref_avg3_sweeps(w_ref, reps, u_ref, len);
        ABI_CALL(avg3_sweeps, w, reps, u, len);
        expect_abi();

        expect_close("u", u, u_ref, len);
        expect_close("w", w, w_ref, len);
        expect_guards("u", u, len);
        expect_guards("w", w, len);
        end();

        vec_free(u); vec_free(w); vec_free(u_ref); vec_free(w_ref);
    }
    return failed_sizes;
}
