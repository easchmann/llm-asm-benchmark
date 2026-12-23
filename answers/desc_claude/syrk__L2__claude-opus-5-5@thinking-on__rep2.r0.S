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

    leaq    (,%rsi,8), %r13        # A row stride in bytes (m*8)
    leaq    (,%rdi,8), %r14        # C row stride in bytes (n*8)
    movq    %rsi, %rbx
    andq    $-4, %rbx              # m rounded down to multiple of 4

    xorq    %r8, %r8               # i = 0
    movq    %rcx, %r9              # Ai = A
    movq    %rdx, %r12             # Crow = C

.Lloop_i:
    xorq    %r10, %r10             # j = 0
    movq    %rcx, %r11             # Aj = A

.Lloop_j:
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rax, %rax             # k = 0
    testq   %rbx, %rbx
    je      .Lreduce

.Lvec:
    vmovupd (%r9,%rax,8), %ymm3
    vmulpd  (%r11,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lvec

.Lreduce:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    cmpq    %rsi, %rax
    jae     .Lstore
.Ltail:
    vmovsd  (%r9,%rax,8), %xmm3
    vmulsd  (%r11,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Ltail

.Lstore:
    vmulsd  %xmm0, %xmm2, %xmm2            # alpha * dot
    vmovsd  (%r12,%r10,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3            # beta * C[i][j]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%r10,8)

    addq    %r13, %r11             # Aj += m
    incq    %r10
    cmpq    %r8, %r10
    jle     .Lloop_j               # while j <= i

    addq    %r13, %r9              # Ai += m
    addq    %r14, %r12             # Crow += n
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lloop_i

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
