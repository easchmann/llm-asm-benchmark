/* call-id: 507467 */
/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 * for (long i = 0; i < n; i++) y[i] = a * x[i] + y[i];
 *
 * System V AMD64 ABI:  n -> %rdi,  a -> %xmm0,  x -> %rsi,  y -> %rdx
 * x and y do not overlap, n >= 1.
 *
 * Bulk with AVX (256-bit), remainder with AVX scalar ops.
 */
        .text
        .p2align 4
        .globl  axpy
        .type   axpy, @function
axpy:
        /* %rdi = n, %xmm0 = a, %rsi = x, %rdx = y */

        /* Broadcast 'a' into all four lanes of %ymm1 (AVX1 style: no AVX2 needed). */
        vunpcklpd       %xmm0, %xmm0, %xmm1     /* %xmm1 = { a, a }            */
        vinsertf128     $1, %xmm1, %ymm1, %ymm1 /* %ymm1 = { a, a, a, a }      */

        movq            %rdi, %rcx              /* %rcx = elements remaining   */

        /* ---------------- main loop: 16 doubles per iteration ---------------- */
.Lvec16:
        cmpq            $16, %rcx
        jb              .Ltail8

        vmovupd            (%rsi), %ymm2
        vmovupd         32(%rsi), %ymm3
        vmovupd         64(%rsi), %ymm4
        vmovupd         96(%rsi), %ymm5

        vmulpd          %ymm1, %ymm2, %ymm2     /* a * x[i..i+3]   */
        vmulpd          %ymm1, %ymm3, %ymm3
        vmulpd          %ymm1, %ymm4, %ymm4
        vmulpd          %ymm1, %ymm5, %ymm5

        vaddpd             (%rdx), %ymm2, %ymm2 /* + y[i..i+3]     */
        vaddpd          32(%rdx), %ymm3, %ymm3
        vaddpd          64(%rdx), %ymm4, %ymm4
        vaddpd          96(%rdx), %ymm5, %ymm5

        vmovupd         %ymm2,    (%rdx)
        vmovupd         %ymm3,  32(%rdx)
        vmovupd         %ymm4,  64(%rdx)
        vmovupd         %ymm5,  96(%rdx)

        addq            $128, %rsi
        addq            $128, %rdx
        subq            $16, %rcx
        jmp             .Lvec16

        /* ---------------- one leftover block of 8 doubles -------------------- */
.Ltail8:
        cmpq            $8, %rcx
        jb              .Lscalar

        vmovupd            (%rsi), %ymm2
        vmulpd          %ymm1, %ymm2, %ymm2     /* a * x[i..i+3] */
        vaddpd             (%rdx), %ymm2, %ymm2 /* + y[i..i+3]   */
        vmovupd         %ymm2,    (%rdx)

        addq            $64, %rsi
        addq            $64, %rdx
        subq            $8, %rcx

        /* ---------------- scalar tail: 0..7 doubles -------------------------- */
.Lscalar:
        testq           %rcx, %rcx
        jz              .Ldone
.Lscalar_loop:
        vmovsd             (%rsi), %xmm2        /* x[i]          */
        vmulsd          %xmm1, %xmm2, %xmm2     /* a * x[i]      */
        vaddsd             (%rdx), %xmm2, %xmm2 /* + y[i]        */
        vmovsd          %xmm2,    (%rdx)        /* y[i] = result */

        addq            $8, %rsi
        addq            $8, %rdx
        decq            %rcx
        jnz             .Lscalar_loop

.Ldone:
        vzeroupper
        ret
        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
