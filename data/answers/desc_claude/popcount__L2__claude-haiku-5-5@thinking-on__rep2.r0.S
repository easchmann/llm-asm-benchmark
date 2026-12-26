/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * counts[i] = number of set bits in a[i], for 0 <= i < n.
 *
 * Uses SSE2 only. Two 64-bit elements are processed per iteration with a
 * SWAR bit-count, and psadbw sums the per-byte counts into each 64-bit lane.
 * An odd trailing element is handled separately so counts is never written
 * past its end. Only caller-saved registers are used and nothing is called.
 *
 * Register use (System V):
 *   rdi = n, rsi = a, rdx = counts
 */

    .text
    .globl popcount
    .type  popcount, @function

    /* Common bit-count of the 64-bit lanes in %xmm0.
       Constants: %xmm4 = 0x5555..., %xmm5 = 0x3333..., %xmm6 = 0x0f0f...,
       %xmm7 = 0. Clobbers %xmm1. Result in %xmm0 (one count per 64-bit lane). */
    .macro POPCOUNT_XMM0
        movdqa  %xmm0, %xmm1
        psrlq   $1, %xmm1
        pand    %xmm4, %xmm1
        psubq   %xmm1, %xmm0            /* 2-bit field counts */

        movdqa  %xmm0, %xmm1
        psrlq   $2, %xmm1
        pand    %xmm5, %xmm1
        pand    %xmm5, %xmm0
        paddq   %xmm1, %xmm0            /* 4-bit field counts */

        movdqa  %xmm0, %xmm1
        psrlq   $4, %xmm1
        paddq   %xmm1, %xmm0
        pand    %xmm6, %xmm0            /* per-byte counts (0..8) */

        psadbw  %xmm7, %xmm0            /* sum of 8 bytes into low 16 bits of each lane */
    .endm

popcount:
    movabsq $0x5555555555555555, %rax
    movq    %rax, %xmm4
    punpcklqdq %xmm4, %xmm4             /* m1 in both lanes */

    movabsq $0x3333333333333333, %rax
    movq    %rax, %xmm5
    punpcklqdq %xmm5, %xmm5             /* m2 in both lanes */

    movabsq $0x0f0f0f0f0f0f0f0f, %rax
    movq    %rax, %xmm6
    punpcklqdq %xmm6, %xmm6             /* m4 in both lanes */

    pxor    %xmm7, %xmm7                /* zero for psadbw */

    movq    %rdi, %r8
    andq    $-2, %r8                    /* r8 = n rounded down to even */
    xorl    %ecx, %ecx                  /* i = 0 */

.Lpair_loop:
    cmpq    %r8, %rcx
    jae     .Lpair_done

    movdqu  (%rsi,%rcx,8), %xmm0        /* a[i], a[i+1] */
    POPCOUNT_XMM0
    movdqu  %xmm0, (%rdx,%rcx,8)        /* counts[i], counts[i+1] */

    addq    $2, %rcx
    jmp     .Lpair_loop

.Lpair_done:
    cmpq    %rdi, %rcx
    jae     .Ldone                      /* no trailing element */

    movq    (%rsi,%rcx,8), %xmm0        /* a[n-1], upper lane zeroed */
    POPCOUNT_XMM0
    movq    %xmm0, (%rdx,%rcx,8)        /* store only counts[n-1] */

.Ldone:
    ret

    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
