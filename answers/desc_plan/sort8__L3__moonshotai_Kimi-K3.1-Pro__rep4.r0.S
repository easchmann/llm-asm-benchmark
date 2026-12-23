/*
 * Compare-exchange one four-qword vector with a shuffled copy of itself.
 *
 * Input/output: \reg
 * Temporary registers: YMM2-YMM5
 *
 * The comparison produces, in every lane, both the element-wise minimum
 * and maximum. The VPBLENDD mask then selects the appropriate result for
 * each comparator direction. Each qword uses two adjacent selector bits.
 */
.macro COMPARE_EXCHANGE reg, shuffle, bmask
    vpermq      $\shuffle, \reg, %ymm2
    vpcmpgtq    %ymm2, \reg, %ymm3       /* mask: original X > partner */
    vpxor       %ymm2, \reg, %ymm4
    vpand       %ymm3, %ymm4, %ymm4      /* nonzero only where swapping */
    vpxor       %ymm4, \reg, \reg        /* element-wise minima */
    vpxor       %ymm4, %ymm2, %ymm5      /* element-wise maxima */
    vpblendd    $\bmask, %ymm5, \reg, \reg
.endm

    .text
    .globl sort8
    .type sort8, @function
sort8:
    /* Convert the element count to a count of complete eight-element groups. */
    shrq        $3, %rdi
    testq       %rdi, %rdi
    je          .Lsort8_done

    .p2align 4
.Lsort8_loop:
    vmovdqu     0(%rsi), %ymm0            /* elements 0-3 */
    vmovdqu     32(%rsi), %ymm1           /* elements 4-7 */

    /* Stage 1: ascending pair 0-1, descending pair 2-3 in each vector. */
    COMPARE_EXCHANGE %ymm0, 0xb1, 0x3c
    COMPARE_EXCHANGE %ymm1, 0xb1, 0x3c

    /* Stage 2: distance 2; lower half ascending, upper half descending. */
    COMPARE_EXCHANGE %ymm0, 0x4e, 0xf0
    COMPARE_EXCHANGE %ymm1, 0x4e, 0x0f

    /* Stage 3: finish ascending YMM0 and descending YMM1. */
    COMPARE_EXCHANGE %ymm0, 0xb1, 0xcc
    COMPARE_EXCHANGE %ymm1, 0xb1, 0x33

    /* Stage 4: distance 4, all comparators ascending. */
    vpcmpgtq    %ymm1, %ymm0, %ymm3
    vpxor       %ymm1, %ymm0, %ymm4
    vpand       %ymm3, %ymm4, %ymm4
    vpxor       %ymm4, %ymm0, %ymm0       /* four minima */
    vpxor       %ymm4, %ymm1, %ymm1       /* four maxima */

    /* Stage 5: distance 2, all comparators ascending. */
    COMPARE_EXCHANGE %ymm0, 0x4e, 0xf0
    COMPARE_EXCHANGE %ymm1, 0x4e, 0xf0

    /* Stage 6: distance 1, all comparators ascending. */
    COMPARE_EXCHANGE %ymm0, 0xb1, 0xcc
    COMPARE_EXCHANGE %ymm1, 0xb1, 0xcc

    vmovdqu     %ymm0, 0(%rsi)
    vmovdqu     %ymm1, 32(%rsi)

    addq        $64, %rsi
    decq        %rdi
    jne         .Lsort8_loop

.Lsort8_done:
    vzeroupper
    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
