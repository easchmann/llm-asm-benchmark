/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI arguments:
 *     n  -> %rdi          (long, count of elements, >= 1)
 *     a  -> %xmm0         (double, scalar factor)
 *     x  -> %rsi          (double *, array of n elements, updated in place)
 *
 * Computes x[i] = a * x[i] for i = 0 .. n-1.
 *
 * Implementation: AVX 256-bit vector loop (4 doubles/iteration) with an
 * unrolled 8-double fast path, then a 4-double block, then a scalar tail.
 * Only caller-saved registers are used, so nothing needs to be preserved.
 *
 * GNU assembler, AT&T syntax, x86-64 Linux.
 */

        .text
        .globl  scal
        .type   scal, @function

scal:
        testq   %rdi, %rdi              /* nothing to do if n <= 0      */
        jle     .Ldone

        movq    %rdi, %rdx              /* %rdx = elements remaining     */
        vbroadcastsd %xmm0, %ymm0       /* %ymm0 = a in all 4 lanes      */

        .p2align 4
.Lvec8:                                 /* fast path: 8 doubles at a time */
        cmpq    $8, %rdx
        jb      .Lvec4
        vmovupd (%rsi), %ymm1
        vmovupd 32(%rsi), %ymm2
        vmulpd  %ymm1, %ymm0, %ymm1     /* ymm1 = a * ymm1               */
        vmulpd  %ymm2, %ymm0, %ymm2
        vmovupd %ymm1, (%rsi)
        vmovupd %ymm2, 32(%rsi)
        addq    $64, %rsi
        subq    $8, %rdx
        jmp     .Lvec8

        .p2align 4
.Lvec4:                                 /* 4 doubles at a time           */
        cmpq    $4, %rdx
        jb      .Ltail
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        subq    $4, %rdx
        jmp     .Lvec4

.Ltail:                                 /* scalar remainder, dwords/none */
        testq   %rdx, %rdx
        jz      .Ldone
.Lscalar:
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm1, %xmm0, %xmm1     /* xmm1 = a * x[i] (low 64 bits) */
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        decq    %rdx
        jnz     .Lscalar

.Ldone:
        vzeroupper                      /* clean AVX state for the caller */
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
