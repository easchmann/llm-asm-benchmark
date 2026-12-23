/* axpy(long n, double a, const double *x, double *y)
 *
 * Computes y[i] = a * x[i] + y[i] for i = 0 .. n-1.
 * Uses AVX/AVX2 (256-bit) for the bulk, 128-bit for a 2-element tail,
 * and a scalar tail for a single leftover element.  No FMA is used so
 * the rounding matches the C reference (multiply then add).
 */

        .text
        .p2align 4
        .globl  axpy
        .type   axpy, @function
axpy:
        movq    %rdi, %rax              /* rax = n, loop-invariant */
        vbroadcastsd %xmm0, %ymm1       /* ymm1 = a,a,a,a  (xmm0 keeps a) */

/* ---------- Stage A: 8 elements per iteration (AVX2, two chains) ---------- */
        movq    %rax, %rdi
        shrq    $3, %rdi                /* qa = n >> 3 */
        testq   %rdi, %rdi
        jz      .La_done
.La_loop:
        vmovupd (%rsi), %ymm2
        vmovupd 32(%rsi), %ymm3
        vmovupd (%rdx), %ymm4
        vmovupd 32(%rdx), %ymm5
        vmulpd  %ymm1, %ymm2, %ymm2
        vmulpd  %ymm1, %ymm3, %ymm3
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm3, %ymm3
        vmovupd %ymm2, (%rdx)
        vmovupd %ymm3, 32(%rdx)
        addq    $64, %rsi
        addq    $64, %rdx
        decq    %rdi
        jnz     .La_loop
.La_done:

/* ---------- Stage B: 4 elements per iteration (AVX2) ---------- */
        movq    %rax, %rdi
        andq    $7, %rdi
        shrq    $2, %rdi                /* qb = (n & 7) >> 2  (0 or 1) */
        testq   %rdi, %rdi
        jz      .Lb_done
.Lb_loop:
        vmovupd (%rsi), %ymm2
        vmovupd (%rdx), %ymm3
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%rdx)
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rdi
        jnz     .Lb_loop
.Lb_done:

/* ---------- Stage C: 2 elements per iteration (SSE2 / 128-bit) ---------- */
        movq    %rax, %rdi
        andq    $3, %rdi
        shrq    $1, %rdi                /* qc = (n & 3) >> 1  (0 or 1) */
        testq   %rdi, %rdi
        jz      .Lc_done
.Lc_loop:
        vmovupd (%rsi), %xmm2
        vmovupd (%rdx), %xmm3
        vmulpd  %xmm1, %xmm2, %xmm2
        vaddpd  %xmm3, %xmm2, %xmm2
        vmovupd %xmm2, (%rdx)
        addq    $16, %rsi
        addq    $16, %rdx
        decq    %rdi
        jnz     .Lc_loop
.Lc_done:

/* ---------- Stage D: 1 element (scalar) ---------- */
        testq   $1, %rax                /* qd = n & 1 */
        jz      .Ld_done
        vmovsd  (%rsi), %xmm2
        vmovsd  (%rdx), %xmm3
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx)
.Ld_done:

        vzeroupper
        ret

        .size   axpy, .-axpy
        .section .note.GNU-stack,"",@progbits
