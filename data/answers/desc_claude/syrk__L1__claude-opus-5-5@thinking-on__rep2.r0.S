    .text
    .globl syrk
    .type syrk, @function
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    movq    %rsi, %r12
    andq    $-4, %r12              # r12 = m rounded down to a multiple of 4
    leaq    (,%rdi,8), %rbx        # rbx = bytes per row of C
    movq    %rdx, %r13             # r13 = &C[i][0]
    movq    %rcx, %r10             # r10 = &A[i][0]
    xorq    %r8, %r8               # i = 0

.Lloop_i:
    movq    %rcx, %r11             # r11 = &A[j][0], j = 0
    xorq    %r9, %r9               # j = 0

.Lloop_j:
    vxorpd  %ymm2, %ymm2, %ymm2    # vector accumulator
    xorq    %rax, %rax             # k = 0
    cmpq    %r12, %rax
    jge     .Lreduce

.Lvec:
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  (%r11,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    cmpq    %r12, %rax
    jl      .Lvec

.Lreduce:
    # horizontal sum of ymm2 into xmm2's low lane
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Ltail:
    cmpq    %rsi, %rax
    jge     .Lfinish
    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  (%r11,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    jmp     .Ltail

.Lfinish:
    vmulsd  %xmm0, %xmm2, %xmm2            # alpha * sum
    vmulsd  (%r13,%r9,8), %xmm1, %xmm3     # beta * C[i][j]
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r13,%r9,8)

    leaq    (%r11,%rsi,8), %r11    # next row of A for j
    incq    %r9
    cmpq    %r8, %r9
    jle     .Lloop_j

    leaq    (%r10,%rsi,8), %r10    # next row of A for i
    addq    %rbx, %r13             # next row of C
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lloop_i

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
