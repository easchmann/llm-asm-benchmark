/* 
 * axpy.S
 *
 *   void axpy(long n, double a, const double *x, double *y);
 *
 * Computes y[i] = a * x[i] + y[i] for i = 0 .. n-1.
 *
 * System V AMD64 (Linux) arguments:
 *   rdi  : n       (long)
 *   xmm0 : a       (double)
 *   rsi  : x       (const double *)
 *   rdx  : y       (double *)
 *
 * Strategy:
 *   - vector body: AVX, 8 doubles per iteration (two 256-bit vectors)
 *   - scalar tail: up to 7 remaining doubles
 *   - unaligned loads/stores, so no alignment of x/y is assumed
 *
 * Clobbers: rax, rcx, rsi, rdx, ymm0-ymm4 (all caller-saved).
 */

        .text
        .globl  axpy
        .type   axpy, @function
        .p2align 5
axpy:
        /* ymm0 = { a, a, a, a } */
        vbroadcastsd    %xmm0, %ymm0

        /* rax = n % 8   (tail element count) */
        movq            %rdi, %rax
        andq            $7,   %rax

        /* rcx = floor(n / 8)   (number of 8-double blocks) */
        movq            %rdi, %rcx
        shrq            $3,   %rcx
        testq           %rcx, %rcx
        jz              .Ltail

        .p2align 5
.Lvec8:
        /* load 8 doubles of x and the matching 8 of y */
        vmovupd         (%rsi),   %ymm1        /* x[i .. i+3]   */
        vmovupd         (%rdx),   %ymm2        /* y[i .. i+3]   */
        vmovupd         32(%rsi), %ymm3        /* x[i+4 .. i+7] */
        vmovupd         32(%rdx), %ymm4        /* y[i+4 .. i+7] */

        vmulpd          %ymm0, %ymm1, %ymm1    /* a * x         */
        vmulpd          %ymm0, %ymm3, %ymm3
        vaddpd          %ymm1, %ymm2, %ymm2    /* a*x + y       */
        vaddpd          %ymm3, %ymm4, %ymm4

        vmovupd         %ymm2, (%rdx)
        vmovupd         %ymm4, 32(%rdx)

        addq            $64, %rsi
        addq            $64, %rdx
        subq            $1,  %rcx
        jne             .Lvec8

.Ltail:
        testq           %rax, %rax
        jz              .Ldone

        .p2align 5
.Ltail_loop:
        vmovsd          (%rsi), %xmm1
        vmulsd          %xmm0,  %xmm1, %xmm1
        vaddsd          (%rdx), %xmm1, %xmm1
        vmovsd          %xmm1,  (%rdx)

        addq            $8, %rsi
        addq            $8, %rdx
        subq            $1, %rax
        jne             .Ltail_loop

.Ldone:
        vzeroupper
        ret

        .size   axpy, .-axpy

        /* Mark the stack as non-executable. */
        .section .note.GNU-stack, "", @progbits
