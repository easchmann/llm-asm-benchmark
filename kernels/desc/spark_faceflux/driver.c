#include "hydro.h"

void spark_faceflux(long n, const double *q, const long *shock, long hybrid, double tiny, double smalldens,
                    double smallpres, double cvisc, double *flux);
void ref_spark_faceflux(long n, const double *q, const long *shock, long hybrid, double tiny, double smalldens,
                        double smallpres, double cvisc, double *flux);

#define G 4

/* tiny: 1 above the smallest density, 2 above the smallest pressure, so that some faces have zero Riemann flux;
 * floors: above the smallest density and pressure */
#ifdef HELDOUT
static const struct {
    long n;
    int scenario, hybrid, tiny, floors;
    double cvisc;
} CASES[] = {{4, TUBE, 0, 0, 0, 0.1}, {6, STRONG, 1, 0, 1, 0.1}, {7, SOD, 1, 0, 0, 0.1}, {9, SMOOTH, 0, 0, 0, 0}, {13, STRONG, 1, 1, 0, 0.1}, {31, CONTACT, 0, 0, 0, 0.1}, {32, SUPERSONIC, 0, 0, 1, 0.1}, {63, VORTEX, 1, 0, 0, 0.05}, {65, NEARFLOOR, 1, 1, 1, 0.1}, {127, SUPERSONIC, 1, 0, 0, 0.1}, {129, STRONG, 0, 2, 0, 0.05}, {255, STRONG, 1, 0, 1, 0.1}, {256, TUBE, 0, 0, 0, 0.1}, {257, STRONG, 1, 0, 1, 0.1}, {511, SOD, 1, 0, 0, 0.1}, {513, SMOOTH, 0, 0, 0, 0}, {1023, STRONG, 1, 1, 0, 0.1}, {1025, CONTACT, 0, 0, 0, 0.1}, {2049, SUPERSONIC, 0, 0, 1, 0.1}, {4099, VORTEX, 1, 0, 0, 0.05}};
#else
static const struct {
    long n;
    int scenario, hybrid, tiny, floors;
    double cvisc;
} CASES[] = {{1, TUBE, 0, 0, 0, 0.1}, {2, STRONG, 1, 0, 1, 0.1}, {3, SOD, 1, 0, 0, 0.1}, {5, SMOOTH, 0, 0, 0, 0},
             {17, STRONG, 1, 1, 0, 0.1}, {40, CONTACT, 0, 0, 0, 0.1}, {64, SUPERSONIC, 0, 0, 1, 0.1},
             {100, VORTEX, 1, 0, 0, 0.05}, {60, NEARFLOOR, 1, 1, 1, 0.1}, {128, SUPERSONIC, 1, 0, 0, 0.1},
             {257, STRONG, 0, 2, 0, 0.05}, {1000, STRONG, 1, 0, 1, 0.1}};
#endif

int main(void)
{
    for (unsigned s = 0; s < sizeof CASES / sizeof *CASES; s++) {
        long n = CASES[s].n, m = n + 2 * G, nf = 5 * (n + 1);
        char label[64];
        snprintf(label, sizeof label, "n%ld_%s%s%s%s", n, SCENARIO[CASES[s].scenario], CASES[s].hybrid ? "_hybrid" : "",
                 CASES[s].tiny ? "_tiny" : "", CASES[s].floors ? "_floors" : "");
        begin(label);

        double *q = vec(7 * m), *want = vec(nf), *again = vec(nf);
        long *shock = ivec(n + 2);
        double tiny = 1e-30, smalldens = 1e-12, smallpres = 1e-12, cvisc = CASES[s].cvisc;
        int regen = 0, ok = 0;
        for (; regen < MAX_REGEN && !ok; regen += !ok) {
            unsigned seed = 7800 + 100 * s + regen + SEED_SALT;
            hydro_state(q, m, CASES[s].scenario, &seed);
            for (long i = 0; i < n + 2; i++)
                shock[i] = rand_r(&seed) % 10 < 3;
            if (CASES[s].tiny)
                tiny = 1.1 * hydro_min(q, m, CASES[s].tiny == 1 ? DENS : PRES);
            if (CASES[s].floors) {
                smalldens = 1.02 * hydro_min(q, m, DENS);
                smallpres = 1.02 * hydro_min(q, m, PRES);
            }
            ref_spark_faceflux(n, q, shock, CASES[s].hybrid, tiny, smalldens, smallpres, cvisc, want);
            double *qx = perturbed(q, 7 * m, &seed);
            ref_spark_faceflux(n, qx, shock, CASES[s].hybrid, tiny, smalldens, smallpres, cvisc, again);
            ok = stable(again, want, nf);
            vec_free(qx);
        }
        report_regen(label, regen, ok);

        double *q0 = copy(q, 7 * m), *flux = vec(nf);
        long *shock0 = icopy(shock, n + 2);
        ABI_CALL(spark_faceflux, n, q, shock, CASES[s].hybrid, tiny, smalldens, smallpres, cvisc, flux);
        expect_abi();

        expect_close_2d("flux", flux, want, n + 1, 5);
        expect_unchanged("q", q, q0, 7 * m);
        iexpect_unchanged("shock", shock, shock0, n + 2);
        expect_guards("q", q, 7 * m);
        iexpect_guards("shock", shock, n + 2);
        expect_guards("flux", flux, nf);
        end();

        vec_free(q); vec_free(q0); vec_free(flux); vec_free(want); vec_free(again);
        ivec_free(shock); ivec_free(shock0);
    }
    return failed_sizes;
}
