/* void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:
 *   %rdi  = n  (long)
 *   %xmm0 = a  (double)
 *   %rsi  = x  (double *)
 *
 * Multiplies x[0..n-1] by a in place.
 * Uses AVX/AVX2 (4 doubles per vector) plus SSE2-friendly scalar tail.
 */

        .text
        .globl  scal
        .type   scal, @function
        .p2align 4
scal:
        testq   %rdi, %rdi              /* nothing to do if n <= 0        */
        jle     .Lreturn

        /* ymm1 = a,a,a,a  (keep xmm0 = a for the scalar tail)             */
        vbroadcastsd %xmm0, %ymm1

        movq    %rsi, %rax              /* running pointer               */
        movq    %rdi, %rcx              /* remaining element count       */

        cmpq    $4, %rcx
        jb      .Lscalar_loop

        .p2align 4
.Lvec_loop:
        vmovupd (%rax), %ymm2           /* unaligned 4x double load      */
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rax)           /* unaligned 4x double store     */
        addq    $32, %rax
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lvec_loop

        testq   %rcx, %rcx
        jz      .Lreturn

        .p2align 4
.Lscalar_loop:
        vmulsd  (%rax), %xmm0, %xmm2    /* x[i] * a                      */
        vmovsd  %xmm2, (%rax)
        addq    $8, %rax
        decq    %rcx
        jnz     .Lscalar_loop

.Lreturn:
        vzeroupper
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
