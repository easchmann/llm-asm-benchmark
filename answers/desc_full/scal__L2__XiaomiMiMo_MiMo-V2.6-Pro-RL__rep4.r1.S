/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:
 *   n  -> rdi
 *   a  -> xmm0
 *   x  -> rsi
 *
 * Computes x[i] = a * x[i] for i = 0 .. n-1 (in place).
 *
 * AVX2 vector path (4 doubles per iteration), then 2-wide and 1-wide
 * tail.  No calls, no stack usage.
 */

        .text
        .globl  scal
        .type   scal, @function
        .p2align 4
scal:
        testq   %rdi, %rdi
        jle     .Lexit

        /* ymm1 = [a, a, a, a] */
        vbroadcastsd %xmm0, %ymm1

        cmpq    $4, %rdi
        jb      .Ltail2

        .p2align 4
.Lloop4:
        vmovupd (%rsi), %ymm2           /* x[i..i+3], unaligned      */
        vmulpd  %ymm2, %ymm1, %ymm2     /* multiply by a             */
        vmovupd %ymm2, (%rsi)           /* store back                */
        addq    $32, %rsi               /* advance by 4 doubles      */
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lloop4

.Ltail2:
        cmpq    $2, %rdi
        jb      .Ltail1

        vmovddup %xmm0, %xmm3           /* xmm3 = [a, a]             */
        vmovupd (%rsi), %xmm4
        vmulpd  %xmm3, %xmm4, %xmm4
        vmovupd %xmm4, (%rsi)
        addq    $16, %rsi
        subq    $2, %rdi

.Ltail1:
        testq   %rdi, %rdi
        jz      .Lexit

        vmulsd  (%rsi), %xmm0, %xmm5    /* memory operand must come first */
        vmovsd  %xmm5, (%rsi)

.Lexit:
        vzeroupper
        ret
        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
