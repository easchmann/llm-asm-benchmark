/* void scal(long n, double a, double *x)
 *
 * System V AMD64 ABI:
 *   rdi = n, xmm0 = a, rsi = x
 *
 * x[i] = a * x[i] for 0 <= i < n, in place.
 * Uses AVX (VEX-encoded) only. No AVX-512, no calls.
 */

    .text
    .globl  scal
    .type   scal, @function

scal:
    testq   %rdi, %rdi
    jle     .Lret                       # n <= 0: nothing to do

    vbroadcastsd %xmm0, %ymm1           # ymm1 = {a, a, a, a}
    xorl    %eax, %eax                  # i = 0

    # Main loop: 8 doubles per iteration while i + 8 <= n
    leaq    -8(%rdi), %rcx              # rcx = n - 8
.Lloop8:
    cmpq    %rcx, %rax
    jg      .Lcheck4
    vmovupd     (%rsi,%rax,8), %ymm2
    vmovupd   32(%rsi,%rax,8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm2,   (%rsi,%rax,8)
    vmovupd %ymm3, 32(%rsi,%rax,8)
    addq    $8, %rax
    jmp     .Lloop8

    # One optional 4-double block while i + 4 <= n
.Lcheck4:
    leaq    -4(%rdi), %rcx              # rcx = n - 4
    cmpq    %rcx, %rax
    jg      .Ltail
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    addq    $4, %rax

    # Scalar tail for the remaining 0..3 elements
.Ltail:
    cmpq    %rdi, %rax
    jge     .Ldone
.Lscalar:
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2         # low lane of ymm1 holds a
    vmovsd  %xmm2, (%rsi,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lscalar

.Ldone:
    vzeroupper                          # avoid AVX/SSE transition penalties
.Lret:
    ret

    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
