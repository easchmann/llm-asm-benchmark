#include "hydro.h"

void spark_shockdetect(long n, const double *q, double tiny, long *shock);
void ref_spark_shockdetect(long n, const double *q, double tiny, long *shock);

#define G 1

/* tiny: 1 twice the smallest density, 2 above every density, so the density guard of the sound speed is used */
static const struct {
    long n;
    int scenario, tiny;
} CASES[] = {{1, STRONG, 0}, {3, STRONG, 1}, {3, SOD, 0}, {8, TUBE, 0}, {40, STRONG, 0}, {50, CONTACT, 0},
             {100, VORTEX, 0}, {60, NEARFLOOR, 1}, {300, NOISE, 0}, {500, NOISE, 2}, {128, SMOOTH, 1},
             {1000, STRONG, 1}};

int main(void)
{
    for (unsigned s = 0; s < sizeof CASES / sizeof *CASES; s++) {
        long n = CASES[s].n, m = n + 2 * G;
        char label[48];
        snprintf(label, sizeof label, "n%ld_%s%s", n, SCENARIO[CASES[s].scenario], CASES[s].tiny ? "_tiny" : "");
        begin(label);

        double *q = vec(7 * m);
        long *want = ivec(n), *again = ivec(n);
        double tiny = 1e-30;
        int regen = 0, ok = 0;
        for (; regen < MAX_REGEN && !ok; regen += !ok) {
            unsigned seed = 7500 + 100 * s + regen;
            hydro_state(q, m, CASES[s].scenario, &seed);
            if (CASES[s].tiny)
                tiny = CASES[s].tiny == 1 ? 2 * hydro_min(q, m, DENS) : 100;
            ref_spark_shockdetect(n, q, tiny, want);
            double *qx = perturbed(q, 7 * m, &seed);
            ref_spark_shockdetect(n, qx, tiny, again);
            ok = same_flags(again, want, n);
            vec_free(qx);
        }
        report_regen(label, regen, ok);

        double *q0 = copy(q, 7 * m);
        long *shock = ivec(n);
        ABI_CALL(spark_shockdetect, n, q, tiny, shock);
        expect_abi();

        expect_equal("shock", shock, want, n);
        expect_unchanged("q", q, q0, 7 * m);
        expect_guards("q", q, 7 * m);
        iexpect_guards("shock", shock, n);
        end();

        vec_free(q); vec_free(q0); ivec_free(shock); ivec_free(want); ivec_free(again);
    }
    return failed_sizes;
}
