/* void scal(long n, double a, double *x)
 * x[i] = a * x[i] for i in [0, n)
 *
 * System V AMD64 ABI:
 *   rdi = n (long), xmm0 = a (double), rsi = x (double *)
 *
 * Uses AVX (ymm, 4 doubles per vector), with an 8-wide unrolled main loop,
 * a 4-wide step, and a scalar tail. No AVX-512, no calls.
 */

    .text
    .globl scal
    .type scal, @function

scal:
    testq   %rdi, %rdi              # if n <= 0, nothing to do
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0       # ymm0 = {a, a, a, a}

    xorq    %rax, %rax              # rax = i (element index)
    movq    %rdi, %rcx
    andq    $-8, %rcx               # rcx = n rounded down to a multiple of 8

.Lloop8:
    cmpq    %rcx, %rax
    jae     .Ltail4
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd 32(%rsi,%rax,8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm1, (%rsi,%rax,8)
    vmovupd %ymm2, 32(%rsi,%rax,8)
    addq    $8, %rax
    jmp     .Lloop8

.Ltail4:
    leaq    4(%rax), %rdx
    cmpq    %rdi, %rdx
    ja      .Ltail1                 # fewer than 4 elements left
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)
    addq    $4, %rax

.Ltail1:
    cmpq    %rdi, %rax
    jae     .Lend
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rax,8)
    incq    %rax
    jmp     .Ltail1

.Lend:
    vzeroupper                      # avoid AVX-SSE transition penalties
.Ldone:
    ret

    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
