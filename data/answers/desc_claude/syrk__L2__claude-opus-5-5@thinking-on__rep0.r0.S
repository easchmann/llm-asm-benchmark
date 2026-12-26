    .text
    .globl  syrk
    .type   syrk, @function
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
syrk:
    pushq   %rbx
    pushq   %r12

    movq    %rsi, %rbx
    andq    $-4, %rbx               # m rounded down to a multiple of 4

    xorq    %r8, %r8                # i = 0
    movq    %rcx, %r10              # r10 = &A[i][0]
    movq    %rdx, %r12              # r12 = &C[i][0]
.Li:
    xorq    %r9, %r9                # j = 0
    movq    %rcx, %r11              # r11 = &A[j][0]
.Lj:
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rax, %rax              # k = 0
.Lk4:
    cmpq    %rbx, %rax
    jge     .Lk4done
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd  (%r11,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $4, %rax
    jmp     .Lk4
.Lk4done:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
.Lk1:
    cmpq    %rsi, %rax
    jge     .Lkdone
    vmovsd  (%r10,%rax,8), %xmm4
    vmulsd  (%r11,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    incq    %rax
    jmp     .Lk1
.Lkdone:
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * sum
    vmovsd  (%r12,%r9,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4     # beta * C[i][j]
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%r9,8)

    incq    %r9
    leaq    (%r11,%rsi,8), %r11
    cmpq    %r8, %r9
    jle     .Lj

    incq    %r8
    leaq    (%r10,%rsi,8), %r10
    leaq    (%r12,%rdi,8), %r12
    cmpq    %rdi, %r8
    jl      .Li

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
