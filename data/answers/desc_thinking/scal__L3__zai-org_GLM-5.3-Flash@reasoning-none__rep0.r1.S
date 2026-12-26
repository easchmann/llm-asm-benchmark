/* call-id: 975919 */
/*
 * void scal(long n, double a, double *x);
 *
 * Multiplies every element of x[0..n-1] by a, in place.
 *
 * System V AMD64 calling convention:
 *   n -> rdi      (1st integer argument)
 *   a -> xmm0     (1st FP argument)
 *   x -> rsi      (2nd integer argument)   <-- pointer is in %rsi, not %rdx
 *
 * Strategy:
 *   - AVX 256-bit loop: 4 doubles per iteration (unaligned vmovupd, so any
 *     element alignment works).
 *   - AVX 128-bit handles a leftover pair of elements (low 128 bits of the
 *     broadcast register hold { a, a }).
 *   - Scalar handles a single leftover element.
 *
 * Only caller-saved registers are used; no stack frame is needed.
 */
        .text
        .p2align 4
        .globl  scal
        .type   scal, @function
scal:
        /* ymm0 = { a, a, a, a }; low xmm lane still holds a */
        vbroadcastsd    %xmm0, %ymm0

        /* Fast path: while n >= 4, process 4 doubles per iteration */
        cmpq    $4, %rdi
        jb      .Ltail

.Lvec:
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lvec

.Ltail:
        testq   %rdi, %rdi
        je      .Ldone

        /* Two leftover elements (low 128 bits of ymm0 = { a, a }) */
        cmpq    $2, %rdi
        jb      .Lone

        vmovupd (%rsi), %xmm1
        vmulpd  %xmm0, %xmm1, %xmm1
        vmovupd %xmm1, (%rsi)
        addq    $16, %rsi
        subq    $2, %rdi

.Lone:
        testq   %rdi, %rdi
        je      .Ldone

        /* Single leftover element */
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi)

.Ldone:
        vzeroupper
        ret
        .size   scal, .-scal

        /* Mark stack as non-executable */
        .section .note.GNU-stack,"",@progbits
