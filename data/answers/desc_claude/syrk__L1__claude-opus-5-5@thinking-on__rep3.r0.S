    .text
    .globl syrk
    .type syrk, @function
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
syrk:
    pushq   %rbx
    pushq   %r12

    movq    %rsi, %r12
    andq    $-4, %r12               # r12 = m rounded down to a multiple of 4

    xorq    %r8, %r8                # i = 0
    movq    %rcx, %r10              # r10 = &A[i][0]
    movq    %rdx, %rbx              # rbx = &C[i][0]
.Li:
    xorq    %r9, %r9                # j = 0
    movq    %rcx, %r11              # r11 = &A[j][0]
.Lj:
    vxorpd  %ymm2, %ymm2, %ymm2     # vector accumulator
    xorq    %rax, %rax              # k = 0
.Lk4:
    cmpq    %r12, %rax
    jge     .Lreduce
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  (%r11,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    jmp     .Lk4
.Lreduce:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2     # scalar sum in xmm2
.Lk1:
    cmpq    %rsi, %rax
    jge     .Ldone
    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  (%r11,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    jmp     .Lk1
.Ldone:
    vmulsd  %xmm0, %xmm2, %xmm2             # alpha * sum
    vmovsd  (%rbx,%r9,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3             # beta * C[i][j]
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rbx,%r9,8)

    leaq    (%r11,%rsi,8), %r11     # next row j of A
    incq    %r9
    cmpq    %r8, %r9
    jle     .Lj

    leaq    (%r10,%rsi,8), %r10     # next row i of A
    leaq    (%rbx,%rdi,8), %rbx     # next row i of C
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Li

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
