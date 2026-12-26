/*
 * void axpy(long n, double a, const double *x, double *y);
 *
 * Computes  y[i] = a * x[i] + y[i]  for i = 0 .. n-1.
 *
 * System V AMD64:  %rdi = n, %xmm0 = a, %rsi = x, %rdx = y
 *
 * Implementation: AVX2 4-wide vector loop (4 doubles / 32 bytes) for the
 * n & ~3 leading elements, then a VEX-encoded scalar tail for the n & 3
 * remaining elements.  Unaligned loads/stores, no over-read, no calls,
 * no callee-saved registers, no stack frame.
 */

        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        /* broadcast a into all four lanes of %ymm0 (lane 0 keeps a) */
        vbroadcastsd    %xmm0, %ymm0

        /* vector block count = n >> 2 */
        movq            %rdi, %rcx
        shrq            $2, %rcx
        je              .Ltail_setup

        .p2align 4
.Lvec:
        vmovupd         (%rsi), %ymm1           /* x[4k .. 4k+3]             */
        vmovupd         (%rdx), %ymm2           /* y[4k .. 4k+3]             */
        vmulpd          %ymm0, %ymm1, %ymm3     /* a * x[.]                  */
        vaddpd          %ymm2, %ymm3, %ymm3     /* a * x[.] + y[.]           */
        vmovupd         %ymm3, (%rdx)           /* store y[4k .. 4k+3]       */
        addq            $32, %rsi               /* advance x by 4 doubles    */
        addq            $32, %rdx               /* advance y by 4 doubles    */
        decq            %rcx
        jnz             .Lvec

.Ltail_setup:
        /* tail element count = n & 3 */
        movq            %rdi, %rax
        andq            $3, %rax
        je              .Ldone

        .p2align 4
.Lscalar:
        vmovsd          (%rsi), %xmm1            /* x[i]                     */
        vmovsd          (%rdx), %xmm2            /* y[i]                     */
        vmulsd          %xmm0, %xmm1, %xmm3      /* a * x[i]                 */
        vaddsd          %xmm2, %xmm3, %xmm3      /* a * x[i] + y[i]          */
        vmovsd          %xmm3, (%rdx)            /* store y[i]               */
        addq            $8, %rsi
        addq            $8, %rdx
        decq            %rax
        jnz             .Lscalar

.Ldone:
        vzeroupper
        ret

        .size   axpy, .-axpy

        .section        .note.GNU-stack,"",@progbits
