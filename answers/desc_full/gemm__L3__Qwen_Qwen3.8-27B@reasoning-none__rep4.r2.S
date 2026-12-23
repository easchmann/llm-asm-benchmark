    .file "gemm.S"
    .globl gemm
    .text
    .p2align 4

# Function signature:
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V x86-64 calling convention:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rcx = C
#   %r8 = A
#   %r9 = B

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Save arguments to callee-saved registers
    # %rdi = ni, %rsi = nj, %rdx = nk
    # %xmm0 = alpha, %xmm1 = beta
    # %rcx = C, %r8 = A, %r9 = B

    movq    %rdi, %r12      # r12 = ni
    movq    %rsi, %r13      # r13 = nj
    movq    %rdx, %r14      # r14 = nk
    movq    %rcx, %r15      # r15 = C
    movq    %r8,  %rbx      # rbx = A
    movq    %r9,  %r10      # r10 = B
    movsd   %xmm0, %xmm3    # xmm3 = alpha
    movsd   %xmm1, %xmm4    # xmm4 = beta

    # Edge cases: if any dimension is 0, return immediately
    cmpq    $0, %r12
    je      .Lreturn
    cmpq    $0, %r13
    je      .Lreturn
    cmpq    $0, %r14
    je      .Lreturn

    # Main loop: for i = 0 to ni-1
    xorq    %r11, %r11      # r11 = i = 0

.Li_loop:
    # for j = 0 to nj-1
    xorq    %r8, %r8        # r8 = j = 0

.Lj_loop:
    # Compute C[i][j] address: C + i*nj + j
    movq    %r11, %r9
    imulq   %r13, %r9       # r9 = i * nj
    addq    %r8, %r9        # r9 = i*nj + j
    leaq    (%r15,%r9,8), %rax  # rax = &C[i][j]

    # Load C[i][j] and scale by beta
    movsd   (%rax), %xmm0
    mulsd   %xmm4, %xmm0    # xmm0 = beta * C[i][j]

    # Initialize accumulator for the dot product
    xorpd   %xmm1, %xmm1    # xmm1 = 0.0

    # k loop: for k = 0 to nk-1
    xorq    %rdi, %rdi      # rdi = k = 0

.Lk_loop:
    # A[i][k] address: A + i*nk + k = rbx + i*r14 + k
    movq    %r11, %rsi
    imulq   %r14, %rsi      # rsi = i * nk
    addq    %rdi, %rsi      # rsi = i*nk + k
    leaq    (%rbx,%rsi,8), %rdx  # rdx = &A[i][k]
    movsd   (%rdx), %xmm2   # xmm2 = A[i][k]

    # B[k][j] address: B + k*nj + j = r10 + k*r13 + j
    movq    %rdi, %rsi
    imulq   %r13, %rsi      # rsi = k * nj
    addq    %r8, %rsi       # rsi = k*nj + j
    leaq    (%r10,%rsi,8), %rdx  # rdx = &B[k][j]
    movsd   (%rdx), %xmm5   # xmm5 = B[k][j]

    # Accumulate: xmm1 += A[i][k] * B[k][j]
    mulsd   %xmm2, %xmm5    # xmm5 = A[i][k] * B[k][j]
    addsd   %xmm5, %xmm1    # xmm1 += A[i][k] * B[k][j]

    # Increment k
    incq    %rdi
    cmpq    %r14, %rdi
    jl      .Lk_loop

    # xmm1 = sum_{k} A[i][k]*B[k][j]
    # result = alpha * xmm1 + beta * C[i][j]
    mulsd   %xmm3, %xmm1    # xmm1 = alpha * sum
    addsd   %xmm0, %xmm1    # xmm1 = alpha*sum + beta*C[i][j]

    # Store result to C[i][j]
    movsd   %xmm1, (%rax)

    # Increment j
    incq    %r8
    cmpq    %r13, %r8
    jl      .Lj_loop

    # Increment i
    incq    %r11
    cmpq    %r12, %r11
    jl      .Li_loop

.Lreturn:
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret
