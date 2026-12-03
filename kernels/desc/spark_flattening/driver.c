#include "hydro.h"

void spark_flattening(long n, const double *q, double *flat);
void ref_spark_flattening(long n, const double *q, double *flat);

#define G 3

#ifdef HELDOUT
static const struct {
    long n;
    int scenario;
} CASES[] = {{4, TUBE}, {6, STRONG}, {7, SOD}, {9, SMOOTH}, {13, STRONG}, {31, CONTACT}, {32, SUPERSONIC}, {63, VORTEX}, {65, NEARFLOOR}, {127, TUBE}, {129, NOISE}, {255, STRONG}, {256, TUBE}, {257, STRONG}, {511, SOD}, {513, SMOOTH}, {1023, STRONG}, {1025, CONTACT}, {2049, SUPERSONIC}, {4099, VORTEX}};
#else
static const struct {
    long n;
    int scenario;
} CASES[] = {{1, TUBE}, {2, STRONG}, {3, SOD}, {5, SMOOTH}, {16, STRONG}, {33, CONTACT}, {64, SUPERSONIC},
             {100, VORTEX}, {60, NEARFLOOR}, {257, TUBE}, {300, NOISE}, {1000, STRONG}};
#endif

int main(void)
{
    for (unsigned s = 0; s < sizeof CASES / sizeof *CASES; s++) {
        long n = CASES[s].n, m = n + 2 * G;
        char label[48];
        snprintf(label, sizeof label, "n%ld_%s", n, SCENARIO[CASES[s].scenario]);
        begin(label);

        double *q = vec(7 * m), *want = vec(n), *again = vec(n);
        int regen = 0, ok = 0;
        for (; regen < MAX_REGEN && !ok; regen += !ok) {
            unsigned seed = 7100 + 100 * s + regen + SEED_SALT;
            hydro_state(q, m, CASES[s].scenario, &seed);
            ref_spark_flattening(n, q, want);
            double *qx = perturbed(q, 7 * m, &seed);
            ref_spark_flattening(n, qx, again);
            ok = stable(again, want, n);
            vec_free(qx);
        }
        report_regen(label, regen, ok);

        double *q0 = copy(q, 7 * m), *flat = vec(n);
        ABI_CALL(spark_flattening, n, q, flat);
        expect_abi();

        expect_close("flat", flat, want, n);
        expect_unchanged("q", q, q0, 7 * m);
        expect_guards("q", q, 7 * m);
        expect_guards("flat", flat, n);
        end();

        vec_free(q); vec_free(q0); vec_free(flat); vec_free(want); vec_free(again);
    }
    return failed_sizes;
}
