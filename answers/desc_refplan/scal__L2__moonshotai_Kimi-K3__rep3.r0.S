# void scal(long n, double a, double *x)
#   n in rdi, a in xmm0, x in rsi
# Computes x[i] = a * x[i] for i in [0, n), n >= 1.

    .text
    .globl scal
    .type scal, @function
scal:
    vbroadcastsd  %xmm0, %ymm0      # ymm0 = [a, a, a, a]; low lane of xmm0 is a

    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n & -4: end index of vector part
    xorl    %ecx, %ecx              # i = 0

    # Vector part: 4 doubles per iteration
.Lvec_loop:
    cmpq    %rax, %rcx
    jge     .Ltail_test
    vmovupd (%rsi,%rcx,8), %ymm1    # load x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1     # multiply by a
    vmovupd %ymm1, (%rsi,%rcx,8)    # store back
    addq    $4, %rcx
    jmp     .Lvec_loop

.Ltail_test:
    cmpq    %rdi, %rcx
    jge     .Ldone

    # Scalar part: remaining 0..3 elements
.Lscalar_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1     # x[i] * a
    vmovsd  %xmm1, (%rsi,%rcx,8)
    addq    $1, %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
