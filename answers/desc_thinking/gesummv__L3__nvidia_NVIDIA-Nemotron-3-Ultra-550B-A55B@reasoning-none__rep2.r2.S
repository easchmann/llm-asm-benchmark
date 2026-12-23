.text
.globl gesummv
.type gesummv, @function

# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
# rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp        # n
    movq    %rsi, %rbx        # A
    movq    %rdx, %r12        # B
    movq    %rcx, %r13        # tmp
    movq    %r8,  %r14        # x
    movq    %r9,  %r15        # y

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd  %xmm0, %ymm2    # ymm2 = alpha
    vbroadcastsd  %xmm1, %ymm3    # ymm3 = beta

    # Compute tmp = beta * (B * x)
    testq   %rbp, %rbp
    jle     .Lcompute_alpha_part

    xorq    %rax, %rax            # row index i = 0
.Louter_beta:
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator = 0
    xorq    %rdi, %rdi            # column index j = 0
    leaq    (%r12,%rax,8), %rdx   # B + i*n (row pointer)

.Linner_beta_vec:
    cmpq    %rbp, %rdi
    jge     .Linner_beta_scalar
    leaq    4(%rdi), %r10
    cmpq    %rbp, %r10
    jg      .Linner_beta_scalar

    vmovupd (%rdx,%rdi,8), %ymm4      # load 4 elements of B
    vmovupd (%r14,%rdi,8), %ymm5      # load 4 elements of x
    vmulpd  %ymm5, %ymm4, %ymm4       # B_ij * x_j
    vaddpd  %ymm4, %ymm0, %ymm0       # accumulate
    addq    $4, %rdi
    jmp     .Linner_beta_vec

.Linner_beta_scalar:
    cmpq    %rbp, %rdi
    jge     .Lbeta_horizontal_add

.Lbeta_scalar_loop:
    vmovsd  (%rdx,%rdi,8), %xmm4
    vmulsd  (%r14,%rdi,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    incq    %rdi
    cmpq    %rbp, %rdi
    jl      .Lbeta_scalar_loop

.Lbeta_horizontal_add:
    # Horizontal sum of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0       # multiply by beta
    vmovsd  %xmm0, (%r13,%rax,8)      # tmp[i] = beta * sum

    incq    %rax
    cmpq    %rbp, %rax
    jl      .Louter_beta

.Lcompute_alpha_part:
    # Compute y = alpha * (A * x) + tmp
    xorq    %rax, %rax            # row index i = 0
.Louter_alpha:
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator = 0
    xorq    %rdi, %rdi            # column index j = 0
    leaq    (%rbx,%rax,8), %rdx   # A + i*n

.Linner_alpha_vec:
    cmpq    %rbp, %rdi
    jge     .Linner_alpha_scalar
    leaq    4(%rdi), %r10
    cmpq    %rbp, %r10
    jg      .Linner_alpha_scalar

    vmovupd (%rdx,%rdi,8), %ymm4      # load 4 elements of A
    vmovupd (%r14,%rdi,8), %ymm5      # load 4 elements of x
    vmulpd  %ymm5, %ymm4, %ymm4       # A_ij * x_j
    vaddpd  %ymm4, %ymm0, %ymm0       # accumulate
    addq    $4, %rdi
    jmp     .Linner_alpha_vec

.Linner_alpha_scalar:
    cmpq    %rbp, %rdi
    jge     .Lalpha_horizontal_add

.Lalpha_scalar_loop:
    vmovsd  (%rdx,%rdi,8), %xmm4
    vmulsd  (%r14,%rdi,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    incq    %rdi
    cmpq    %rbp, %rdi
    jl      .Lalpha_scalar_loop

.Lalpha_horizontal_add:
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0       # multiply by alpha

    # Add tmp[i]
    vaddsd  (%r13,%rax,8), %xmm0, %xmm0

    # Store result to y[i]
    vmovsd  %xmm0, (%r15,%rax,8)

    incq    %rax
    cmpq    %rbp, %rax
    jl      .Louter_alpha

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gesummv, .-gesummv
