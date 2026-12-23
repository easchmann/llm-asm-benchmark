/* call-id: 260886 */
/*
 * void scal(long n, double a, double *x);
 *
 * Multiplies each element of x[0..n-1] by a, in place.
 *
 * System V AMD64 calling convention:
 *   n -> rdi
 *   a -> xmm0
 *   x -> rdx
 *
 * Strategy:
 *   - AVX 256-bit loop: 4 doubles per iteration (unaligned vmovupd, so any
 *     element alignment works).
 *   - SSE2 handles a leftover pair of elements.
 *   - Scalar handles a single leftover element.
 *
 * Only caller-saved registers are used; no stack frame is needed.
 */
        .text
        .p2align 4
        .globl  scal
        .type   scal, @function
scal:
        /* ymm0 = { a, a, a, a }; xmm0 still holds a in its low lane */
        vbroadcastsd    %xmm0, %ymm0

        /* Fast path: while n >= 4, process 4 doubles per iteration */
        cmpq    $4, %rdi
        jb      .Ltail

.Lvec:
        vmovupd (%rdx), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rdx)
        addq    $32, %rdx
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lvec

.Ltail:
        testq   %rdi, %rdi
        je      .Ldone

        /* Two leftover elements with SSE2 (works at any alignment) */
        cmpq    $2, %rdi
        jb      .Lone

        unpcklpd %xmm0, %xmm0          /* xmm0 = { a, a } */
        movupd  (%rdx), %xmm1
        mulpd   %xmm0, %xmm1
        movupd  %xmm1, (%rdx)
        addq    $16, %rdx
        subq    $2, %rdi

.Lone:
        testq   %rdi, %rdi
        je      .Ldone

        /* Single leftover element */
        movsd   (%rdx), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, (%rdx)

.Ldone:
        vzeroupper
        ret
        .size   scal, .-scal

        /* Mark stack as non-executable */
        .section .note.GNU-stack,"",@progbits
