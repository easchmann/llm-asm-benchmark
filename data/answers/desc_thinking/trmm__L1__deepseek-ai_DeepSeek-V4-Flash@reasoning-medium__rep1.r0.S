    .text
    .globl trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp           # align stack, reserve for alpha
    movsd   %xmm0, (%rsp)      # store alpha

    movq    %rdi, %r12         # m
    movq    %rsi, %r13         # n
    movq    %rdx, %r14         # A
    movq    %rcx, %r15         # B

    # strides
    shlq    $3, %r12           # m*8
    movq    %r12, %r9          # strideA = m*8
    shrq    $3, %r12           # restore m
    shlq    $3, %r13           # n*8
    movq    %r13, %r10         # strideB = n*8
    shrq    $3, %r13           # restore n

    xorq    %rbx, %rbx         # i = 0
    cmpq    %r12, %rbx
    jge     .Lend

.Louter_loop:
    xorq    %r8, %r8           # j0 = 0

    # main vector loop (4 columns at a time)
    cmpq    $4, %r13
    jl      .Lscalar_rest

.Lmain_loop:
    movq    %r13, %rax
    subq    %r8, %rax
    cmpq    $4, %rax
    jl      .Lscalar_rest

    vxorpd  %ymm0, %ymm0, %ymm0    # accumulator = 0

    # k loop: for k = i+1; k < m; k++
    leaq    1(%rbx), %rcx          # k = i+1
    cmpq    %r12, %rcx
    jge     .Lk_done

.Lk_loop:
    # A[k][i] -> broadcast
    movq    %rcx, %rax
    imulq   %r9, %rax
    leaq    (%r14,%rax), %rax
    leaq    (%rax,%rbx,8), %rdx
    vbroadcastsd (%rdx), %ymm2

    # B[k][j0..j0+3]
    movq    %rcx, %rax
    imulq   %r10, %rax
    leaq    (%r15,%rax), %rax
    leaq    (%rax,%r8,8), %rdx
    vmovupd (%rdx), %ymm3

    # acc += A[k][i] * B[k][j]
    vfmadd231pd %ymm3, %ymm2, %ymm0

    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lk_loop

.Lk_done:
    # sum in ymm0
    # load original B[i][j0..j0+3]
    movq    %rbx, %rax
    imulq   %r10, %rax
    leaq    (%r15,%rax), %rax
    leaq    (%rax,%r8,8), %rdx
    vmovupd (%rdx), %ymm1

    vaddpd  %ymm0, %ymm1, %ymm1    # orig + sum
    vbroadcastsd (%rsp), %ymm3      # alpha
    vmulpd  %ymm3, %ymm1, %ymm1    # alpha * (...)

    vmovupd %ymm1, (%rdx)

    addq    $4, %r8
    jmp     .Lmain_loop

.Lscalar_rest:
    cmpq    %r13, %r8
    jge     .Lnext_i

.Lscalar_j_loop:
    xorpd   %xmm4, %xmm4           # sum = 0

    leaq    1(%rbx), %rcx          # k = i+1
    cmpq    %r12, %rcx
    jge     .Lscalar_k_done

.Lscalar_k_loop:
    # A[k][i] (scalar)
    movq    %rcx, %rax
    imulq   %r9, %rax
    leaq    (%r14,%rax), %rax
    leaq    (%rax,%rbx,8), %rdx
    movsd   (%rdx), %xmm5

    # B[k][j]
    movq    %rcx, %rax
    imulq   %r10, %rax
    leaq    (%r15,%rax), %rax
    leaq    (%rax,%r8,8), %rdx
    movsd   (%rdx), %xmm6

    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm4

    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lscalar_k_loop

.Lscalar_k_done:
    # B[i][j] (scalar)
    movq    %rbx, %rax
    imulq   %r10, %rax
    leaq    (%r15,%rax), %rax
    leaq    (%rax,%r8,8), %rdx
    movsd   (%rdx), %xmm0

    addsd   %xmm4, %xmm0            # orig + sum
    movsd   (%rsp), %xmm1           # alpha
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx)

    incq    %r8
    cmpq    %r13, %r8
    jl      .Lscalar_j_loop

.Lnext_i:
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Louter_loop

.Lend:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
