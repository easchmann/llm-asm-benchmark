/* void scal(long n, double a, double *x)
 *   for (i = 0; i < n; i++) x[i] = a * x[i];
 *
 * System V AMD64 ABI:
 *   rdi = n, xmm0 = a, rsi = x
 *
 * Uses AVX/AVX2 (VEX-encoded), no AVX-512, no calls.
 */

    .text
    .globl scal
    .type  scal, @function

scal:
    testq   %rdi, %rdi
    jle     .Ldone                  # n <= 0: nothing to do

    vbroadcastsd %xmm0, %ymm1       # ymm1 = {a, a, a, a}
    xorl    %eax, %eax              # i = 0

    # Main loop: 16 doubles per iteration (4 x ymm)
.Lmain:
    leaq    16(%rax), %r8
    cmpq    %rdi, %r8
    jg      .Lmid                   # fewer than 16 left

    vmovupd    (%rsi,%rax,8), %ymm2
    vmovupd  32(%rsi,%rax,8), %ymm3
    vmovupd  64(%rsi,%rax,8), %ymm4
    vmovupd  96(%rsi,%rax,8), %ymm5

    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5

    vmovupd %ymm2,    (%rsi,%rax,8)
    vmovupd %ymm3,  32(%rsi,%rax,8)
    vmovupd %ymm4,  64(%rsi,%rax,8)
    vmovupd %ymm5,  96(%rsi,%rax,8)

    addq    $16, %rax
    jmp     .Lmain

    # Middle loop: 4 doubles per iteration (1 x ymm)
.Lmid:
    leaq    4(%rax), %r8
    cmpq    %rdi, %r8
    jg      .Ltail                  # fewer than 4 left

    vmovupd    (%rsi,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)

    addq    $4, %rax
    jmp     .Lmid

    # Scalar tail: 0-3 remaining elements
.Ltail:
    cmpq    %rdi, %rax
    jge     .Lend

    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)

    incq    %rax
    jmp     .Ltail

.Lend:
    vzeroupper                      # avoid AVX/SSE transition penalties
.Ldone:
    ret

    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
