# void axpy(long n, double a, const double *x, double *y)
#
# Computes y[i] = a*x[i] + y[i] for i in [0, n-1]  (y is read and written).
# System V AMD64: n in %rdi, a in %xmm0, x in %rsi, y in %rdx.
#
# Implementation: 4-wide AVX loop for n>>2 chunks, then an optional 2-wide
# 128-bit tail (n & 2) and an optional scalar tail (n & 1).
# Separate vmulpd + vaddpd (no FMA), so results match scalar IEEE-754 code.
# Leaf function: no calls, no stack frame, no callee-saved registers touched.

    .text
    .globl axpy
    .type axpy, @function
axpy:
    vbroadcastsd %xmm0, %ymm0       # ymm0 = (a,a,a,a); low 128 bits = (a,a), lane 0 = a
    movq    %rdi, %rcx
    shrq    $2, %rcx                # %rcx = n4 = n >> 2   (4-element chunks)
    andq    $3, %rdi                # %rdi = m  = n & 3    (tail count)
    xorl    %eax, %eax              # %rax = i = 0

    testq   %rcx, %rcx
    je      .Ltail2

    .p2align 4,,15
.Lloop4:                            # i = 0, 4, 8, ..., 4*n4 - 4
    vmovupd (%rsi, %rax, 8), %ymm1  # load  x[i..i+3]
    vmovupd (%rdx, %rax, 8), %ymm2  # load  y[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1     # a * x
    vaddpd  %ymm2, %ymm1, %ymm2     # a*x + y
    vmovupd %ymm2, (%rdx, %rax, 8)  # store y[i..i+3]
    addq    $4, %rax
    decq    %rcx
    jne     .Lloop4

.Ltail2:                            # i = n & ~3  (after the main loop)
    testb   $2, %dil
    je      .Ltail1
    vmovupd (%rsi, %rax, 8), %xmm1  # load  x[i], x[i+1]
    vmovupd (%rdx, %rax, 8), %xmm2  # load  y[i], y[i+1]
    vmulpd  %xmm0, %xmm1, %xmm1     # (a,a) * x
    vaddpd  %xmm2, %xmm1, %xmm2     # + y
    vmovupd %xmm2, (%rdx, %rax, 8)  # store y[i], y[i+1]
    addq    $2, %rax

.Ltail1:
    testb   $1, %dil
    je      .Ldone
    vmovsd  (%rsi, %rax, 8), %xmm1  # load  x[i]
    vmovsd  (%rdx, %rax, 8), %xmm2  # load  y[i]
    vmulsd  %xmm0, %xmm1, %xmm1     # a * x
    vaddsd  %xmm2, %xmm1, %xmm2     # + y
    vmovsd  %xmm2, (%rdx, %rax, 8)  # store y[i]

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
