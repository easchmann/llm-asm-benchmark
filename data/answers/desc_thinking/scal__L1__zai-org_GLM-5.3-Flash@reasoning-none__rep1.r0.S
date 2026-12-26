/* call-id: 689776 */
/*
 * void scal(long n, double a, double *x)
 *
 *   for (i = 0; i < n; i++) x[i] = a * x[i];
 *
 * System V AMD64 (Linux):  n -> rdi,  a -> xmm0,  x -> rsi
 *
 * Strategy:
 *   - broadcast `a` into a ymm register (4 doubles per lane set)
 *   - main loop: two 4-wide vector multiplies per iteration (8 doubles)
 *   - one extra 4-wide vector when (n & 4) != 0
 *   - scalar loop for the final 0..3 elements
 *
 * Only VEX (AVX/AVX2) instructions are used, so there is no legacy-SSE
 * state to alias. No callee-saved registers are touched, no calls made.
 */

        .text
        .p2align 4
        .globl  scal
        .type   scal, @function
scal:
        /* ymm1 = { a, a, a, a } */
        vbroadcastsd    %xmm0, %ymm1

        movq    %rdi, %r9               /* r9 = n                            */
        andq    $-8, %r9                /* r9 = largest multiple of 8 <= n   */
        xorl    %eax, %eax              /* rax = i = 0 (element index)       */

.Lloop8:                                /* while (i < r9): process x[i..i+7] */
        vmulpd  (%rsi,%rax,8), %ymm1, %ymm0
        vmulpd  32(%rsi,%rax,8), %ymm1, %ymm2
        vmovupd %ymm0, (%rsi,%rax,8)
        vmovupd %ymm2, 32(%rsi,%rax,8)
        addq    $8, %rax
        cmpq    %r9, %rax
        jne     .Lloop8

        testb   $4, %dil                /* (n & 4) != 0 -> one more 4-vector */
        je      .Ltail
        vmulpd  (%rsi,%rax,8), %ymm1, %ymm0
        vmovupd %ymm0, (%rsi,%rax,8)

.Ltail:                                 /* here rax == n - (n & 3)           */
        andl    $3, %edi                /* rdi = leftover element count 0..3 */
        jz      .Ldone
        leaq    (%rsi,%rax,8), %rsi     /* rsi = &x[n - (n & 3)]             */

.Ltail_loop:
        vmulsd  (%rsi), %xmm1, %xmm0    /* xmm0 = a * x[i]                   */
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rsi
        subq    $1, %rdi
        jne     .Ltail_loop

.Ldone:
        vzeroupper
        ret
        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
