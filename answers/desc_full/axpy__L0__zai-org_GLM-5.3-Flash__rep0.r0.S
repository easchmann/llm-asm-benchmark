# void axpy(long n, double a, const double *x, double *y)
#   y[i] = a * x[i] + y[i]  for i in [0, n)
#
# System V AMD64 calling convention:
#   rdi = n, xmm0 = a, rsi = x, rdx = y
#
# Strategy: process 4 doubles per iteration with AVX (256-bit),
# then finish the remainder with scalar SSE/AVX double ops.
# a is kept broadcast in ymm0 (lower xmm lane also holds a).

    .text
    .p2align 4
    .globl axpy
    .type axpy, @function
axpy:
    # ymm0 = broadcast a into all four lanes (AVX2)
    vbroadcastsd %xmm0, %ymm0

    # Main vector loop: while n >= 4
    cmp     $4, %rdi
    jb      .Lscalar
.Lloop:
    vmovupd (%rsi), %ymm1           # load x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1     # a * x[i..i+3]
    vaddpd  (%rdx), %ymm1, %ymm1    # + y[i..i+3]
    vmovupd %ymm1, (%rdx)           # store back to y
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rdi
    cmp     $4, %rdi
    jae     .Lloop

.Lscalar:
    # Scalar tail loop: handle remaining 0..3 elements
    test    %rdi, %rdi
    je      .Ldone
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1           # load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1     # a * x[i]  (lane 0 of ymm0 holds a)
    vaddsd  (%rdx), %xmm1, %xmm1    # + y[i]
    vmovsd  %xmm1, (%rdx)           # store y[i]
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jne     .Lscalar_loop

.Ldone:
    ret
    .size axpy, .-axpy
