/* call-id: 317820 */
/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 * for (long i = 0; i < n; i++) y[i] = a * x[i] + y[i];
 *
 * System V AMD64 ABI:  n -> %rdi,  a -> %xmm0,  x -> %rsi,  y -> %rdx
 * x and y do not overlap, n >= 1.
 *
 * A ymm register holds only 4 doubles (32 bytes).  The previous version's
 * tail block advanced 64 bytes (8 doubles) / subtracted 8 from the counter
 * while computing only one ymm (4 doubles), so 4 elements were silently
 * skipped (left as plain y[i]).  Fix: the 8-double tail block now uses
 * two ymm registers.
 */
        .text
        .p2align 4
        .globl  axpy
        .type   axpy, @function
axpy:
        /* %rdi = n, %xmm0 = a, %rsi = x, %rdx = y */

        /* Broadcast 'a' into all four lanes of %ymm1 (AVX1 style). */
        vunpcklpd       %xmm0, %xmm0, %xmm1     /* %xmm1 = { a, a }            */
        vinsertf128     $1, %xmm1, %ymm1, %ymm1 /* %ymm1 = { a, a, a, a }      */

        movq            %rdi, %rcx              /* %rcx = elements remaining   */

        /* ---------------- main loop: 16 doubles per iteration ---------------- */
.Lvec16:
        cmpq            $16, %rcx
        jb              .Ltail8

        vmovupd            (%rsi), %ymm2        /* x[i..i+3]      */
        vmovupd         32(%rsi), %ymm3         /* x[i+4..i+7]    */
        vmovupd         64(%rsi), %ymm4         /* x[i+8..i+11]   */
        vmovupd         96(%rsi), %ymm5         /* x[i+12..i+15]  */

        vmulpd          %ymm1, %ymm2, %ymm2     /* a * x[i..i+3]   */
        vmulpd          %ymm1, %ymm3, %ymm3     /* a * x[i+4..i+7] */
        vmulpd          %ymm1, %ymm4, %ymm4     /* a * x[i+8..i+11]*/
        vmulpd          %ymm1, %ymm5, %ymm5     /* a * x[i+12..15] */

        vaddpd             (%rdx), %ymm2, %ymm2 /* + y[i..i+3]     */
        vaddpd          32(%rdx), %ymm3, %ymm3  /* + y[i+4..i+7]   */
        vaddpd          64(%rdx), %ymm4, %ymm4  /* + y[i+8..i+11]  */
        vaddpd          96(%rdx), %ymm5, %ymm5  /* + y[i+12..i+15] */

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

        vmovupd            (%rsi), %ymm2        /* x[i..i+3]   */
        vmovupd         32(%rsi), %ymm3         /* x[i+4..i+7] */
        vmulpd          %ymm1, %ymm2, %ymm2     /* a * x[i..i+3]   */
        vmulpd          %ymm1, %ymm3, %ymm3     /* a * x[i+4..i+7] */
        vaddpd             (%rdx), %ymm2, %ymm2 /* + y[i..i+3]     */
        vaddpd          32(%rdx), %ymm3, %ymm3  /* + y[i+4..i+7]   */
        vmovupd         %ymm2,    (%rdx)
        vmovupd         %ymm3,  32(%rdx)

        addq            $64, %rsi               /* 8 doubles = 64 bytes */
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
