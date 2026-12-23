/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 calling convention:
 *   n  -> %rdi          (long, >= 1)
 *   a  -> %xmm0         (double)
 *   x  -> %rdx          (double *)
 *
 * Computes  x[i] = a * x[i]  for 0 <= i < n  (in place).
 *
 * Implementation: broadcast the scalar across a 256-bit register, then
 *   - a main loop that processes 16 doubles (4 YMM vectors) per iteration,
 *   - a secondary loop that processes  4 doubles (1 YMM vector) per iteration,
 *   - a scalar cleanup loop for the last 0..3 elements.
 * Only VEX-encoded unaligned loads/stores are used, so x may have any
 * alignment.  No callee-saved registers are touched, no stack frame is used,
 * and no external functions are called.  SSE2 / AVX / AVX2 only (no AVX-512).
 */

        .text
        .p2align 4
        .globl  scal
        .type   scal, @function
scal:
        testq   %rdi, %rdi              /* n <= 0 -> nothing to do (n >= 1 normally) */
        jle     .Lexit

        movq    %rdi, %rcx              /* %rcx = number of doubles still to do */
        vbroadcastsd %xmm0, %ymm1       /* %ymm1 = a a a a */

        /* ---- main loop: 16 doubles per iteration ------------------------ */
        cmpq    $16, %rcx
        jl      .Lvec4

        .p2align 4
.Lvec16:
        vmovupd 0(%rdx),   %ymm2
        vmovupd 32(%rdx),  %ymm3
        vmovupd 64(%rdx),  %ymm4
        vmovupd 96(%rdx),  %ymm5
        vmulpd  %ymm1, %ymm2, %ymm2
        vmulpd  %ymm1, %ymm3, %ymm3
        vmulpd  %ymm1, %ymm4, %ymm4
        vmulpd  %ymm1, %ymm5, %ymm5
        vmovupd %ymm2, 0(%rdx)
        vmovupd %ymm3, 32(%rdx)
        vmovupd %ymm4, 64(%rdx)
        vmovupd %ymm5, 96(%rdx)
        addq    $128, %rdx
        subq    $16, %rcx
        cmpq    $16, %rcx
        jge     .Lvec16

        /* ---- 4 doubles per iteration ----------------------------------- */
.Lvec4:
        cmpq    $4, %rcx
        jl      .Lscalar

        .p2align 4
.Lvec4loop:
        vmovupd (%rdx), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rdx)
        addq    $32, %rdx
        subq    $4, %rcx
        cmpq    $4, %rcx
        jge     .Lvec4loop

        /* ---- scalar tail: 0..3 elements -------------------------------- */
.Lscalar:
        testq   %rcx, %rcx
        jz      .Lexit

.Lscalarloop:
        vmulsd  (%rdx), %xmm1, %xmm2
        vmovsd  %xmm2, (%rdx)
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lscalarloop

.Lexit:
        vzeroupper
        ret
        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
