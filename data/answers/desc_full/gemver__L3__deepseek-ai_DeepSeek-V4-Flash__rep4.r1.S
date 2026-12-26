    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x,
#             const double *y, const double *z)

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Save function arguments
    movq    %rdi, %r10           # r10 = n
    movsd   %xmm0, %xmm6         # alpha
    movsd   %xmm1, %xmm7         # beta
    movq    %rcx, %r15           # r15 = A
    movq    %r8, %r12            # r12 = u1
    movq    %r9, %r13            # r13 = v1
    movq    16(%rbp), %r14       # r14 = u2
    movq    24(%rbp), %rbx       # rbx = v2
    movq    32(%rbp), %r11       # r11 = w
    movq    40(%rbp), %r9        # r9 = x
    movq    48(%rbp), %r8        # r8 = y
    movq    56(%rbp), %rsi       # rsi = z

    # ======================
    # Step 1: A += u1*v1^T + u2*v2^T
    # ======================
    xorq    %rax, %rax           # i = 0
.L1_outer:
    movsd   (%r12,%rax,8), %xmm0 # u1[i]
    movsd   (%r14,%rax,8), %xmm1 # u2[i]
    vbroadcastsd %xmm0, %ymm0    # ymm0 = u1[i] replicated
    vbroadcastsd %xmm1, %ymm1    # ymm1 = u2[i] replicated
    
    movq    %rax, %rcx
    imulq   %r10, %rcx           # rcx = i*n (element offset)
    shlq    $3, %rcx             # rcx = i*n*8 (byte offset)
    
    xorq    %rdx, %rdx           # j = 0
.L1_inner:
    leaq    (%r15,%rcx), %rsi    # base address of row i
    leaq    (%rsi,%rdx,8), %rsi  # address of A[i*n + j]
    
    vmovupd (%rsi), %ymm2        # load 4 doubles from A
    vmovupd (%r13,%rdx,8), %ymm3 # v1[j..j+3]
    vmovupd (%rbx,%rdx,8), %ymm4 # v2[j..j+3]
    
    vmulpd  %ymm0, %ymm3, %ymm3  # u1[i]*v1
    vmulpd  %ymm1, %ymm4, %ymm4  # u2[i]*v2
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    
    vmovupd %ymm2, (%rsi)        # store back
    
    addq    $4, %rdx             # j += 4
    cmpq    %r10, %rdx
    jl      .L1_inner

    incq    %rax
    cmpq    %r10, %rax
    jl      .L1_outer

    # ======================
    # Step 2: x = beta * (A^T * y) + x + z
    # ======================
    xorq    %rax, %rax           # i = 0
.L2_i:
    vxorpd  %ymm0, %ymm0, %ymm0  # sum = 0
    xorq    %rdx, %rdx           # j = 0
.L2_j:
    # A[j*n + i]
    movq    %rdx, %rcx
    imulq   %r10, %rcx           # j*n
    addq    %rax, %rcx           # + i
    leaq    (%r15,%rcx,8), %rcx  # address of A[j*n + i]
    vmovsd  (%rcx), %xmm1        # A[j*n + i]
    vmovsd  (%r8,%rdx,8), %xmm2  # y[j]
    vmulsd  %xmm1, %xmm2, %xmm1  # A*y[j]
    vaddsd  %xmm1, %xmm0, %xmm0  # sum += ...
    
    addq    $1, %rdx
    cmpq    %r10, %rdx
    jl      .L2_j

    vmulsd  %xmm7, %xmm0, %xmm0  # beta * sum
    vaddsd  (%r9,%rax,8), %xmm0, %xmm0  # + x[i]
    vaddsd  (%rsi,%rax,8), %xmm0, %xmm0  # + z[i]
    vmovsd  %xmm0, (%r9,%rax,8)  # store to x[i]

    incq    %rax
    cmpq    %r10, %rax
    jl      .L2_i

    # ======================
    # Step 3: w = alpha * (A * x_new) + w
    # ======================
    xorq    %rax, %rax           # i = 0
.L3_i:
    vxorpd  %ymm0, %ymm0, %ymm0  # sum = 0
    xorq    %rdx, %rdx           # j = 0
.L3_j:
    # A[i*n + j]
    movq    %rax, %rcx
    imulq   %r10, %rcx           # i*n
    addq    %rdx, %rcx           # + j
    leaq    (%r15,%rcx,8), %rcx  # address of A[i*n + j]
    vmovsd  (%rcx), %xmm1        # A[i*n + j]
    vmovsd  (%r9,%rdx,8), %xmm2  # x_new[j]
    vmulsd  %xmm1, %xmm2, %xmm1  # A*x_new[j]
    vaddsd  %xmm1, %xmm0, %xmm0  # sum += ...
    
    addq    $1, %rdx
    cmpq    %r10, %rdx
    jl      .L3_j

    vmulsd  %xmm6, %xmm0, %xmm0  # alpha * sum
    vaddsd  (%r11,%rax,8), %xmm0, %xmm0  # + w[i]
    vmovsd  %xmm0, (%r11,%rax,8)  # store to w[i]

    incq    %rax
    cmpq    %r10, %rax
    jl      .L3_i

    # Restore registers and return
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size gemver, .-gemver
