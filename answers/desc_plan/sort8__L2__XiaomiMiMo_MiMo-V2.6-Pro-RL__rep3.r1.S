/*
 * void sort8(long n, long *a);
 *
 * Sorts in place every block of 8 consecutive longs:
 *   for each g = 0 .. n/8-1:  a[8g] <= a[8g+1] <= ... <= a[8g+7]
 *
 * x86-64, System V AMD64 ABI, GNU assembler, AT&T syntax, SSE2/AVX/AVX2.
 * No calls, no callee-saved registers, no stack usage.
 *
 * Algorithm per group (8 longs = 2 ymm registers):
 *   ymm0 = x0 x1 x2 x3        (a[8g+0 .. 8g+3])
 *   ymm1 = x4 x5 x6 x7        (a[8g+4 .. 8g+7])
 *   A: sort ymm0 ASC   with 5-comparator network (0,1)(2,3)(0,2)(1,3)(1,2)
 *   B: sort ymm1 DESC  with the mirrored network (min/max roles exchanged),
 *      so that asc(4) ++ desc(4) is a bitonic sequence.
 *   C: length-8 bitonic merge (min at lower index):
 *        C1: (0,4)(1,5)(2,6)(3,7)   -> one 256-bit compare between ymm0/ymm1
 *        C2: (0,2)(1,3) & (4,6),(5,7)
 *        C3: (0,1)(2,3) & (4,5),(6,7)
 *
 * Simd primitives (AVX2 has no signed 64-bit min/max, so use compare+blend):
 *   vpcmpgtq / vpblendvb x2  give per-lane MIN and MAX exactly (signed).
 *
 *   H = horizontal swap of one or two disjoint lane pairs of one register
 *       via vpermq:
 *       vpermq / vpcmpgtq / vpblendvb x2 / vpblendd            (5 insns)
 *       (bit i of the *dword* blend immediate set -> dword-pair i, i.e.
 *        qword i, receives MAX; clear -> MIN)
 *
 * Lane maps used (vpermq immediate = src lane of result lane 0..3):
 *   0xB1 -> [1,0,3,2] : swaps (0,1) and (2,3)   together
 *   0x4E -> [2,3,0,1] : swaps (0,2) and (1,3)   together
 *   0xD8 -> [0,2,1,3] : swap  (1,2)  alone
 *
 * NOTE: AVX2 has no `vpblendq`; the per-qword blend is spelled `vpblendd`
 * with the immediate expanded to dword granularity (qword i -> bits 2i,2i+1):
 *   qword 0x0A -> dword 0xCC,  0x0C -> 0xF0,  0x04 -> 0x30,
 *   qword 0x05 -> dword 0x33,  0x03 -> 0x0F,  0x02 -> 0x0C.
 */

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4
sort8:
        cmpq    $8, %rdi
        jl      .Ldone                  /* n < 8 (also n <= 0): nothing to do */
        movq    %rdi, %rcx
        shrq    $3, %rcx                /* rcx = n/8, number of groups (>= 1) */

        .p2align 4
.Lloop:
        /* ---------------- load one group ---------------- */
        vmovdqu (%rsi), %ymm0           /* x0 x1 x2 x3 */
        vmovdqu 32(%rsi), %ymm1         /* x4 x5 x6 x7 */

        /* ---- Step A: sort ymm0 ascending (min at lower lane) ---- */
        /* A1: lanes (0,1) and (2,3) : lane 0,2 get MIN -> qword imm 0x0A */
        vpermq    $0xB1, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3           /* S = (ymm0 > ymm2) */
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4    /* MIN = S ? ymm2 : ymm0 */
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm5    /* MAX = S ? ymm0 : ymm2 */
        vpblendd  $0xCC, %ymm5, %ymm4, %ymm0    /* MAX where qword 1,3 */
        /* A2: lanes (0,2) and (1,3) : lane 0,1 get MIN -> qword imm 0x0C */
        vpermq    $0x4E, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
        vpblendd  $0xF0, %ymm5, %ymm4, %ymm0    /* MAX where qword 2,3 */
        /* A3: lane (1,2) : lane 1 gets MIN -> qword imm 0x04 */
        vpermq    $0xD8, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
        vpblendd  $0x30, %ymm5, %ymm4, %ymm0    /* MAX where qword 2 */

        /* ---- Step B: sort ymm1 DESCENDING (max at lower lane) ---- */
        /* B1: mirrored qword immediate 0x05 */
        vpermq    $0xB1, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
        vpblendd  $0x33, %ymm5, %ymm4, %ymm1    /* MAX where qword 0,2 */
        /* B2: mirrored qword immediate 0x03 */
        vpermq    $0x4E, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
        vpblendd  $0x0F, %ymm5, %ymm4, %ymm1    /* MAX where qword 0,1 */
        /* B3: mirrored qword immediate 0x02 */
        vpermq    $0xD8, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
        vpblendd  $0x0C, %ymm5, %ymm4, %ymm1    /* MAX where qword 1 */

        /* ---- C1: vertical (0,4)(1,5)(2,6)(3,7), min -> ymm0 ---- */
        vpcmpgtq  %ymm1, %ymm0, %ymm2           /* S = (ymm0 > ymm1) */
        vpblendvb %ymm2, %ymm1, %ymm0, %ymm3    /* MIN = S ? ymm1 : ymm0 */
        vpblendvb %ymm2, %ymm0, %ymm1, %ymm1    /* MAX = S ? ymm0 : ymm1 */
        vmovdqa   %ymm3, %ymm0                  /* ymm0 = MIN */

        /* ---- C2: ymm0 lanes (0,2),(1,3) and ymm1 lanes (4,6),(5,7) ---- */
        vpermq    $0x4E, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
        vpblendd  $0xF0, %ymm5, %ymm4, %ymm0    /* MAX where qword 2,3 */
        vpermq    $0x4E, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
        vpblendd  $0xF0, %ymm5, %ymm4, %ymm1    /* MAX where qword 2,3 */

        /* ---- C3: ymm0 lanes (0,1),(2,3) and ymm1 lanes (4,5),(6,7) ---- */
        vpermq    $0xB1, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
        vpblendd  $0xCC, %ymm5, %ymm4, %ymm0    /* MAX where qword 1,3 */
        vpermq    $0xB1, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
        vpblendd  $0xCC, %ymm5, %ymm4, %ymm1    /* MAX where qword 1,3 */

        /* ---------------- store the sorted group ---------------- */
        vmovdqu   %ymm0, (%rsi)
        vmovdqu   %ymm1, 32(%rsi)

        /* ---------------- next group ---------------- */
        addq      $64, %rsi
        decq      %rcx
        jnz       .Lloop

.Ldone:
        vzeroupper
        ret

        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
