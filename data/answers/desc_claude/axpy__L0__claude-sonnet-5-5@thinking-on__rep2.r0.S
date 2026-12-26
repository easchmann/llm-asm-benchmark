    .text
    .globl axpy
    .type axpy, @function
# void axpy(long n, double a, const double *x, double *y)
# rdi = n, xmm0 = a, rsi = x, rdx = y
axpy:
    vbroadcastsd %xmm0, %ymm1
    cmpq    $8, %rdi
    jl      .Lcheck4

.Lloop8:
    vmulpd  (%rsi), %ymm1, %ymm2
    vmulpd  32(%rsi), %ymm1, %ymm3
    vaddpd  (%rdx), %ymm2, %ymm2
    vaddpd  32(%rdx), %ymm3, %ymm3
    vmovupd %ymm2, (%rdx)
    vmovupd %ymm3, 32(%rdx)
    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %rdi
    cmpq    $8, %rdi
    jge     .Lloop8

.Lcheck4:
    cmpq    $4, %rdi
    jl      .Lscalar
    vmulpd  (%rsi), %ymm1, %ymm2
    vaddpd  (%rdx), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi

.Lscalar:
    testq   %rdi, %rdi
    jle     .Ldone
.Lloop1:
    vmulsd  (%rsi), %xmm0, %xmm2
    vaddsd  (%rdx), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop1

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
