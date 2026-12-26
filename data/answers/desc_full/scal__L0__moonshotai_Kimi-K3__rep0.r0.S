/* void scal(long n, double a, double *x)
 *
 * System V AMD64 calling convention:
 *   %rdi  = n   (long, n >= 1)
 *   %xmm0 = a   (double)
 *   %rsi  = x   (double *, updated in place)
 *
 * for (long i = 0; i < n; i++)
 *     x[i] = a * x[i];
 */
    .text
    .globl  scal
    .type   scal, @function
scal:
    /* Replicate the scalar multiplier into all 4 lanes of %ymm1. */
    vbroadcastsd %xmm0, %ymm1

    xorq    %rax, %rax              /* i = 0 */
    leaq    -3(%rdi), %rcx          /* main loop runs while i < n - 3,
                                       i.e. while i+4 <= n            */

    jmp     .Lcheck4
.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm2    /* load x[i..i+3] (no alignment assumed) */
    vmulpd  %ymm1, %ymm2, %ymm2     /* multiply by a in all lanes            */
    vmovupd %ymm2, (%rsi,%rax,8)    /* store back                            */
    addq    $4, %rax
.Lcheck4:
    cmpq    %rcx, %rax
    jl      .Lloop4

    /* Scalar remainder: 0 to 3 elements */
.Ltail:
    cmpq    %rdi, %rax
    jge     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)
    incq    %rax
    jmp     .Ltail

.Ldone:
    vzeroupper                      /* avoid SSE/AVX transition penalties   */
    ret
    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
