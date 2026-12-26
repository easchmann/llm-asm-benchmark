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

    # Registers:
    # rdi = n, rsi = alpha, rdx = beta
    # rcx = A, r8 = u1, r9 = v1
    # 16(%rbp) = u2, 24(%rbp) = v2
    # 32(%rbp) = w, 40(%rbp) = x
    # 48(%rbp) = y, 56(%rbp) = z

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
    # Step 1: A += u1* v1^T + u2* v2^T
    # ======================
    xorq    %rax, %rax           # i = 0
    .L1_outer:
        xorq    %rdx, %rdx       # j = 0
        leaq    (%rax,%rax,8), %rcx   # rcx = i*8 (double offset)
        movq    %r15, %rdi       # rdi = A
        imulq   %r10, %rcx       # rcx = i*n (element offset)
        movsd   (%r12,%rax,8), %xmm0   # u1[i]
        movsd   (%r14,%rax,8), %xmm1   # u2[i]
        vbroadcastsd %xmm0, %ymm0      # ymm0 = u1[i] replicated
        vbroadcastsd %xmm1, %ymm1      # ymm1 = u2[i] replicated

        .L1_inner:
            # A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
            movq    %rcx, %rsi
            addq    %rdx, %rsi
            leaq    (%rdi,%rsi,8), %rsi   # address of A[i*n + j]

            vmovupd (%rsi), %ymm2          # load 4 doubles from A
            vmovupd (%r13,%rdx,8), %ymm3   # v1[j..j+3]
            vmovupd (%rbx,%rdx,8), %ymm4   # v2[j..j+3]

            vmulpd  %ymm0, %ymm3, %ymm3    # u1[i]*v1
            vmulpd  %ymm1, %ymm4, %ymm4    # u2[i]*v2
            vaddpd  %ymm3, %ymm2, %ymm2
            vaddpd  %ymm4, %ymm2, %ymm2

            vmovupd %ymm2, (%rsi)          # store back

            addq    $4, %rdx               # j += 4
            cmpq    %r10, %rdx
            jl      .L1_inner

        incq    %rax
        cmpq    %r10, %rax
        jl      .L1_outer

    # ======================
    # Step 2: x = beta * (A^T * y) + x + z
    # ======================
    vzeroall                         # clear all ymm registers
    # We'll compute temp = A^T*y into a temporary buffer (use stack)

    # Since we cannot allocate unknown size, we'll keep a small 4-element buffer for accumulating. 
    # Actually, we'll compute directly into x.
    #
    # For each i:
    #   new_x[i] = beta * ( sum_j A[j*n + i] * y[j] ) + x[i] + z[i]
    #
    # We'll use unrolled accumulation.

    xorq    %rax, %rax              # i = 0
.L2_i:
    vxorpd  %ymm0, %ymm0, %ymm0     # sum = 0
    xorq    %rdx, %rdx              # j = 0
.L2_j:
    # A[j*n + i]
    movq    %rdx, %rcx
    imulq   %r10, %rcx              # j*n
    addq    %rax, %rcx              # + i
    leaq    (%r15,%rcx,8), %rcx     # address of A[j*n + i]
    vmovupd (%rcx), %ymm1           # load 4 A elements (for i..i+3)
    vmovupd (%r8,%rdx,8), %ymm2     # y[j]
    vbroadcastsd %xmm2, %ymm2       # replicate y[j] for all lanes
    vmulpd  %ymm1, %ymm2, %ymm1     # A * y[j]
    vaddpd  %ymm1, %ymm0, %ymm0     # sum += ...
    addq    $1, %rdx
    cmpq    %r10, %rdx
    jl      .L2_j

    # Now ymm0 contains sum for i..i+3 (but we need only for real i)
    # We'll extract scalar and update x[i]
    vmovddup %xmm0, %xmm1           # duplicate low double (for element i)
    vmovsd  %xmm1, %xmm0, %xmm1     # just in case
    vmovq   %xmm0, %xmm2            # low 64 bits
    movsd   %xmm2, %xmm3            # double
    mulsd   %xmm7, %xmm3            # beta * sum
    addsd   (%r9,%rax,8), %xmm3     # + x[i]
    addsd   (%rsi,%rax,8), %xmm3    # + z[i]
    movsd   %xmm3, (%r9,%rax,8)     # store to x[i]

    incq    %rax
    cmpq    %r10, %rax
    jl      .L2_i

    # ======================
    # Step 3: w = alpha * (A * x_new) + w
    # ======================
    xorq    %rax, %rax              # i = 0
.L3_i:
    vxorpd  %ymm0, %ymm0, %ymm0     # sum = 0
    xorq    %rdx, %rdx              # j = 0
.L3_j:
    # A[i*n + j]
    movq    %rax, %rcx
    imulq   %r10, %rcx              # i*n
    addq    %rdx, %rcx              # + j
    leaq    (%r15,%rcx,8), %rcx     # address of A[i*n + j]
    vmovupd (%rcx), %ymm1           # A[i*n + j..j+3]
    vmovupd (%r9,%rdx,8), %ymm2     # x_new[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rdx
    cmpq    %r10, %rdx
    jl      .L3_j

    # Now ymm0 has sum for this i (but we only need first double)
    vmovq   %xmm0, %xmm1
    mulsd   %xmm6, %xmm1           # alpha * sum
    addsd   (%r11,%rax,8), %xmm1   # + w[i]
    movsd   %xmm1, (%r11,%rax,8)   # store to w[i]

    incq    %rax
    cmpq    %r10, %rax
    jl      .L3_i

    # Restore registers
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size gemver, .-gemver
