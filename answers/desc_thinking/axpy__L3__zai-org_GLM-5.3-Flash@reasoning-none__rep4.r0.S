/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 * System V AMD64 (Linux) calling convention:
 *   %rdi  = n
 *   %xmm0 = a
 *   %rsi  = x
 *   %rdx  = y
 *
 * Computes y[i] += a * x[i] for i = 0 .. n-1.
 *
 * Strategy:
 *   - Build {a,a,a,a} in a ymm register (plain AVX, no FMA, no AVX-512).
 *   - Main loop processes 8 doubles (two 256-bit chunks) per iteration.
 *   - A single 4-double chunk handles a multiple-of-4 remainder.
 *   - A scalar loop finishes 0..3 leftover elements.
 *   - VEX-encoded instructions with memory operands are used so that any
 *     alignment of x/y (not 32-byte aligned) is handled without faulting.
 *
 * Clobbers only caller-saved registers (argument registers themselves).
 * No stack frame, no function calls.
 */

        .text
        .p2align 4
        .globl  axpy
        .type   axpy, @function
axpy:
        /* %ymm1 = { a, a, a, a }
           Keep %xmm0 untouched so it can serve as the scalar `a' in the
           tail loop.  vmovddup duplicates the low 64 bits across an xmm;
           vinsertf128 copies it into the high 128-bit half.            */
        vmovddup    %xmm0, %xmm1                 /* %xmm1 = { a, a }        */
        vinsertf128 $1, %xmm1, %ymm1, %ymm1      /* %ymm1 = { a, a, a, a }  */

        /* ----------------- main loop: 8 doubles / iteration ----------------- */
        cmpq    $8, %rdi
        jl      .Ltail4
.Lloop8:
        vmulpd  (%rsi), %ymm1, %ymm2             /* t = a * x[i  ..i  +3]   */
        vaddpd  (%rdx), %ymm2, %ymm2             /* t += y[i  ..i  +3]      */
        vmovupd %ymm2, (%rdx)                    /* y[i  ..i  +3] = t       */
        vmulpd  32(%rsi), %ymm1, %ymm3           /* t = a * x[i+4..i+7]     */
        vaddpd  32(%rdx), %ymm3, %ymm3
        vmovupd %ymm3, 32(%rdx)
        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %rdi
        cmpq    $8, %rdi
        jge     .Lloop8

        /* ----------------- remaining 4-double chunk (if any) ---------------- */
.Ltail4:
        cmpq    $4, %rdi
        jl      .Ltail
        vmulpd  (%rsi), %ymm1, %ymm2
        vaddpd  (%rdx), %ymm2, %ymm2
        vmovupd %ymm2, (%rdx)
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi

        /* ----------------- scalar tail: 0 .. 3 elements --------------------- */
.Ltail:
        testq   %rdi, %rdi
        je      .Ldone
.Lscalar:
        vmulsd  (%rsi), %xmm0, %xmm1             /* t = a * x[i]            */
        vaddsd  (%rdx), %xmm1, %xmm1             /* t += y[i]               */
        vmovsd  %xmm1, (%rdx)                    /* y[i] = t                */
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jne     .Lscalar

.Ldone:
        vzeroupper
        ret
.Lend:
        .size   axpy, .Lend - axpy

        .section .note.GNU-stack,"",@progbits
