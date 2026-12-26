// endless timed loop of one bench.c program, run as load on the other cores by perf_rate.py
// build: gcc -O2 -I kernels/desc/common -DBENCH_C='"<kernel>/bench.c"' load.c ref.o answer.o -lm
#define main bench_main
#include BENCH_C
#undef main

int main(int argc, char **argv)
{
    double count[NCOUNTERS];
    setup(argc > 1 && !strcmp(argv[1], "large"));
    for (int i = 0; i < narrays; i++) {
        arrays[i].pristine = malloc(arrays[i].bytes);
        memcpy(arrays[i].pristine, arrays[i].data, arrays[i].bytes);
    }
    double first = sample(1, count);
    int batch = batchable && first < BATCH_NS ? (int)(BATCH_NS / (first > 1 ? first : 1)) + 1 : 1;
    printf("ready\n");
    fflush(stdout);
    for (;;)
        sample(batch, count);
}
