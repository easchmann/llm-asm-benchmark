/* sort8(long n, long *a)
 *
 * Sorts each independent group of 8 consecutive int64 elements ascending,
 * in place.  Branch-free AVX2 bitonic sorting network (no AVX-512, no calls).
 *
 * System V AMD64: rdi = n (positive multiple of 8), rsi = a.
 * Clobbers only caller-saved state: rax, rdx, ymm0..ymm5, flags.
 *
 * Method per 8-element group:
 *   1. Load as two 4-int64 vectors, sort each ascending
 *      (optimal 5-comparator network: CE(0,1)(2,3); CE(0,2)(1,3); CE(1,2)).
 *   2. Reverse one sorted half -> concat is bitonic; one lane-wise min/max
 *      split gives the 4 smallest (bitonic) and 4 largest (bitonic).
 *   3. Finish each bitonic 4-sequence: CE distance 2, then distance 1.
 *   4. Store both sorted halves back.
 *
 * Signed 64-bit min/max without VPMINSQ (AVX2):
 *   M = (W > T) via VPCMPGTQ; min = M ? T : W; max = M ? W : T.
 */

/* ---- compare-exchange stage shapes on a working vector W = [w0 w1 w2 w3] --
 * T, M, LO, HI are scratch registers, all distinct from W.
 * vpermq imm selects dst lanes (imm >> 2i) & 3, so:
 *   0xB1 -> [w1 w0 w3 w2]   0x4E -> [w2 w3 w0 w1]   0xD8 -> [w0 w2 w1 w3]
 * vpcmpgtq  T, W, M        : M  = (W > T), per signed 64-bit lane
 * vpblendvb M, T, W, LO    : LO = M ? T : W  = lane-wise min
 * vpblendvb M, W, T, HI    : HI = M ? W : T  = lane-wise max
 * (ties are harmless: equal value lands in both outputs)
 */

/* compare-exchange pairs (0,1) and (2,3): W <- [min01 max01 min23 max23] */
.macro STAGE_ADJ W, T, M, LO, HI
    vpermq      $0xB1, \W, \T
    vpcmpgtq    \T, \W, \M
    vpblendvb   \M, \T, \W, \LO
    vpblendvb   \M, \W, \T, \HI
    vpunpcklqdq \HI, \LO, \W
.endm

/* compare-exchange pairs (0,2) and (1,3): W <- [min02 min13 max02 max13] */
.macro STAGE_HALF W, T, M, LO, HI
    vpermq      $0x4E, \W, \T
    vpcmpgtq    \T, \W, \M
    vpblendvb   \M, \T, \W, \LO
    vpblendvb   \M, \W, \T, \HI
    vpblendd    $0xF0, \HI, \LO, \W
.endm

/* compare-exchange pair (1,2): W <- [w0 min12 max12 w3] */
.macro STAGE_MID W, T, M, LO, HI
    vpermq      $0xD8, \W, \T
    vpcmpgtq    \T, \W, \M
    vpblendvb   \M, \T, \W, \LO
    vpblendvb   \M, \W, \T, \HI
    vpblendd    $0xF0, \HI, \LO, \W
.endm

    .text
    .p2align 4
    .globl sort8
    .type  sort8, @function
sort8:
    testq   %rdi, %rdi
    jle     .Lret                    /* defensive: nothing to do if n <= 0 */
    movq    %rsi, %rax               /* p = a                             */
    leaq    (%rsi,%rdi,8), %rdx      /* e = a + n (byte end pointer)      */

    .p2align 4
.Lgroup:                             /* process one 8-element group (64 B) */
    vmovdqu (%rax), %ymm0            /* a[0..3] */
    vmovdqu 32(%rax), %ymm1          /* a[4..7] */

    /* sort each 4-element half ascending */
    STAGE_ADJ  %ymm0, %ymm4, %ymm5, %ymm2, %ymm3
    STAGE_HALF %ymm0, %ymm4, %ymm5, %ymm2, %ymm3
    STAGE_MID  %ymm0, %ymm4, %ymm5, %ymm2, %ymm3

    STAGE_ADJ  %ymm1, %ymm4, %ymm5, %ymm2, %ymm3
    STAGE_HALF %ymm1, %ymm4, %ymm5, %ymm2, %ymm3
    STAGE_MID  %ymm1, %ymm4, %ymm5, %ymm2, %ymm3

    /* bitonic merge split (distance 4):
       asc(ymm0) ++ reverse asc(ymm1) is bitonic; lane-wise split yields
       the 4 smallest (bitonic) in ymm2 and the 4 largest (bitonic) in ymm3 */
    vpermq      $0x1B, %ymm1, %ymm4  /* ymm4 = [y3 y2 y1 y0], descending */
    vpcmpgtq    %ymm4, %ymm0, %ymm5
    vpblendvb   %ymm5, %ymm4, %ymm0, %ymm2   /* lane-wise min */
    vpblendvb   %ymm5, %ymm0, %ymm4, %ymm3   /* lane-wise max */

    /* finish each bitonic half: distance 2, then distance 1.
       ymm0/ymm1 are dead now, reuse as scratch. */
    STAGE_HALF %ymm2, %ymm4, %ymm5, %ymm0, %ymm1
    STAGE_ADJ  %ymm2, %ymm4, %ymm5, %ymm0, %ymm1
    STAGE_HALF %ymm3, %ymm4, %ymm5, %ymm0, %ymm1
    STAGE_ADJ  %ymm3, %ymm4, %ymm5, %ymm0, %ymm1

    vmovdqu %ymm2, (%rax)            /* sorted a[0..3] */
    vmovdqu %ymm3, 32(%rax)          /* sorted a[4..7] */

    addq    $64, %rax
    cmpq    %rdx, %rax
    jb      .Lgroup

.Lret:
    vzeroupper
    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
