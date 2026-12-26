/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:  n in %rdi, a in %xmm0, x in %rsi
 * In-place scaling: x[i] = a * x[i] for i = 0 .. n-1
 *
 * Implementation notes:
 *  - a is duplicated across both lanes of %xmm0 (unpcklpd) so one packed
 *    multiply (mulpd, SSE2) scales two doubles at a time.
 *  - Main loop handles 8 elements per iteration (4 packed multiplies),
 *    then a 2-wide loop, then a scalar element if needed.
 *  - Unaligned loads/stores are used, so no assumptions about the
 *    alignment of x beyond what a double array guarantees.
 *  - Only caller-saved registers (and %rdi/%rsi/%rcx/ymm-free SSE regs)
 *    are touched; no stack usage, no calls.
 */

        .text
        .globl  scal
        .type   scal, @function
        .p2align 4
scal:
        testq   %rdi, %rdi              /* n <= 0 : nothing to do        */
        jle     .Ldone

        movq    %rdi, %rcx              /* rcx = remaining element count */
        unpcklpd %xmm0, %xmm0           /* xmm0 = (a, a)                 */

        /* ---- main loop: 8 elements (64 bytes) per iteration ---- */
        .p2align 4
.Lloop8:
        cmpq    $8, %rcx
        jb      .Ltail2

        movupd  (%rsi),   %xmm1
        movupd  16(%rsi), %xmm2
        movupd  32(%rsi), %xmm3
        movupd  48(%rsi), %xmm4

        mulpd   %xmm0, %xmm1
        mulpd   %xmm0, %xmm2
        mulpd   %xmm0, %xmm3
        mulpd   %xmm0, %xmm4

        movupd  %xmm1, (%rsi)
        movupd  %xmm2, 16(%rsi)
        movupd  %xmm3, 32(%rsi)
        movupd  %xmm4, 48(%rsi)

        addq    $64, %rsi
        subq    $8, %rcx
        jmp     .Lloop8

        /* ---- remaining pairs of elements ---- */
        .p2align 4
.Ltail2:
        cmpq    $2, %rcx
        jb      .Ltail1

        movupd  (%rsi), %xmm1
        mulpd   %xmm0, %xmm1
        movupd  %xmm1, (%rsi)

        addq    $16, %rsi
        subq    $2, %rcx
        jmp     .Ltail2

        /* ---- possible last element ---- */
.Ltail1:
        testq   %rcx, %rcx
        jz      .Ldone

        movsd   (%rsi), %xmm1
        mulsd   %xmm0, %xmm1            /* low lane of %xmm0 still holds a */
        movsd   %xmm1, (%rsi)

.Ldone:
        ret
        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
