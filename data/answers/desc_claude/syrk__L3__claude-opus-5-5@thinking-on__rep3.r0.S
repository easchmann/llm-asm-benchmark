    .text
    .globl syrk
    .type syrk, @function
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    leaq    0(,%rsi,8), %r14        # r14 = m*8 (row stride of A in bytes)
    leaq    0(,%rdi,8), %r15        # r15 = n*8 (row stride of C in bytes)
    movq    %rsi, %r13
    andq    $-4, %r13               # r13 = m & ~3

    xorq    %r8, %r8                # i = 0
    movq    %rcx, %r9               # r9  = &A[i*m]
    movq    %rdx, %r10              # r10 = &C[i*n]
.Lloop_i:
    xorq    %r11, %r11              # j = 0
    movq    %rcx, %r12              # r12 = &A[j*m]
.Lloop_j:
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rax, %rax              # k = 0
    testq   %r13, %r13
    jz      .Lreduce
.Lvec:
    vmovupd (%r9,%rax,8), %ymm3
    vmovupd (%r12,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    cmpq    %r13, %rax
    jb      .Lvec
.Lreduce:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    cmpq    %rsi, %rax
    jae     .Ldone_k
.Ltail:
    vmovsd  (%r9,%rax,8), %xmm3
    vmulsd  (%r12,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Ltail
.Ldone_k:
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * dot
    vmovsd  (%r10,%r11,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3     # beta * C[i][j]
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%r11,8)

    addq    %r14, %r12
    incq    %r11
    cmpq    %r8, %r11
    jbe     .Lloop_j

    addq    %r14, %r9
    addq    %r15, %r10
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lloop_i

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
