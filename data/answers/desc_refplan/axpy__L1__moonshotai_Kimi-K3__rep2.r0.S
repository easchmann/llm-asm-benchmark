# void axpy(long n, double a, const double *x, double *y)
#
# System V calling convention:
#   n  -> rdi
#   a  -> xmm0
#   x  -> rsi
#   y  -> rdx
#
# Computes y[i] = a * x[i] + y[i] for i = 0 .. n-1.
# Uses AVX (4 doubles/iteration) with an AVX scalar tail.
# Only caller-saved registers are used; the stack is untouched.

    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    movq    %rdi, %rax                  # rax = n
    andq    $-4, %rax                   # rax = n & -4 (end of vector part)
    vbroadcastsd %xmm0, %ymm0           # ymm0 = [a, a, a, a]
    xorl    %ecx, %ecx                  # i = 0

# ---- vector part: process 4 doubles per iteration ----
    jmp     .Lvec_test
.Lvec_body:
    vmovupd (%rsi,%rcx,8), %ymm1            # ymm1 = x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1             # ymm1 = a * x[i..i+3]
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1     # ymm1 += y[i..i+3]
    vmovupd %ymm1, (%rdx,%rcx,8)            # y[i..i+3] = ymm1
    addq    $4, %rcx
.Lvec_test:
    cmpq    %rax, %rcx
    jb      .Lvec_body

# ---- scalar part: handle the remaining n mod 4 elements ----
    jmp     .Ltail_test
.Ltail_body:
    vmovsd  (%rsi,%rcx,8), %xmm1            # xmm1 = x[i]
    vmulsd  %xmm0, %xmm1, %xmm1             # xmm1 = a * x[i]
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1     # xmm1 += y[i]
    vmovsd  %xmm1, (%rdx,%rcx,8)            # y[i] = xmm1
    incq    %rcx
.Ltail_test:
    cmpq    %rdi, %rcx
    jb      .Ltail_body

    vzeroupper
    ret
    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
