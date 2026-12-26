# gemver: A += u1*v1^T + u2*v2^T ; x += beta*A^T*y + z ; w += alpha*A*x
# System V AMD64, GNU as, AT&T syntax, AVX/AVX2 (no AVX-512)
#
# Arguments:
#   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = u1, rcx = v1,
#   r8 = u2, r9 = v2, stack: w, x, y, z

    .text
    .globl  gemver
    .type   gemver, @function
gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # stack args now at: 56(%rsp)=w, 64(%rsp)=x, 72(%rsp)=y, 80(%rsp)=z

    movq    %rdi, %rbp          # rbp = n
    movq    %rsi, %rbx          # rbx = A
    movq    %rdx, %r12          # r12 = u1
    movq    %rcx, %r13          # r13 = v1
    movq    %r8,  %r14          # r14 = u2
    movq    %r9,  %r15          # r15 = v2
    movq    %rbp, %r8
    andq    $-4, %r8            # r8 = n rounded down to multiple of 4

    # ---------------- Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorq    %rsi, %rsi          # i = 0
.L1_i:
    vbroadcastsd (%r12,%rsi,8), %ymm2   # u1[i] in all lanes
    vbroadcastsd (%r14,%rsi,8), %ymm3   # u2[i] in all lanes
    movq    %rbp, %rax
    imulq   %rsi, %rax          # i*n
    leaq    (%rbx,%rax,8), %rdx # rdx = &A[i][0]
    xorq    %rcx, %rcx          # j = 0
.L1_jvec:
    cmpq    %r8, %rcx
    jae     .L1_jrem
    vmovupd (%rdx,%rcx,8), %ymm4        # A[i][j..j+3]
    vmovupd (%r13,%rcx,8), %ymm5        # v1[j..j+3]
    vmulpd  %ymm5, %ymm2, %ymm6         # u1[i]*v1[j]
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd (%r15,%rcx,8), %ymm5        # v2[j..j+3]
    vmulpd  %ymm5, %ymm3, %ymm6         # u2[i]*v2[j]
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%rcx,8)
    addq    $4, %rcx
    jmp     .L1_jvec
.L1_jrem:
    cmpq    %rbp, %rcx
    jae     .L1_next
    vmovsd  (%rdx,%rcx,8), %xmm4
    vmovsd  (%r13,%rcx,8), %xmm5
    vmulsd  %xmm5, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4
    vmovsd  (%r15,%rcx,8), %xmm5
    vmulsd  %xmm5, %xmm3, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .L1_jrem
.L1_next:
    incq    %rsi
    cmpq    %rbp, %rsi
    jb      .L1_i

    # ---------------- Phase 2: x[i] += beta*A[j][i]*y[j] (row-wise accumulate)
    movq    72(%rsp), %r12      # r12 = y
    movq    80(%rsp), %r13      # r13 = z
    movq    64(%rsp), %r14      # r14 = x
    vbroadcastsd %xmm1, %ymm1   # beta in all lanes (xmm1 low still = beta)
    xorq    %rsi, %rsi          # j = 0
.L2_j:
    vbroadcastsd (%r12,%rsi,8), %ymm2   # y[j] in all lanes
    movq    %rbp, %rax
    imulq   %rsi, %rax
    leaq    (%rbx,%rax,8), %rdx # rdx = &A[j][0]
    xorq    %rcx, %rcx          # i = 0
.L2_ivec:
    cmpq    %r8, %rcx
    jae     .L2_irem
    vmovupd (%rdx,%rcx,8), %ymm4        # A[j][i..i+3]
    vmulpd  %ymm1, %ymm4, %ymm4         # beta*A[j][i]
    vmulpd  %ymm2, %ymm4, %ymm4         # *y[j]
    vmovupd (%r14,%rcx,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rcx,8)
    addq    $4, %rcx
    jmp     .L2_ivec
.L2_irem:
    cmpq    %rbp, %rcx
    jae     .L2_next
    vmovsd  (%rdx,%rcx,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r14,%rcx,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r14,%rcx,8)
    incq    %rcx
    jmp     .L2_irem
.L2_next:
    incq    %rsi
    cmpq    %rbp, %rsi
    jb      .L2_j

    # ---------------- x[i] += z[i]
    xorq    %rcx, %rcx
.L2z_vec:
    cmpq    %r8, %rcx
    jae     .L2z_rem
    vmovupd (%r14,%rcx,8), %ymm4
    vaddpd  (%r13,%rcx,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rcx,8)
    addq    $4, %rcx
    jmp     .L2z_vec
.L2z_rem:
    cmpq    %rbp, %rcx
    jae     .L3_init
    vmovsd  (%r14,%rcx,8), %xmm4
    vaddsd  (%r13,%rcx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rcx,8)
    incq    %rcx
    jmp     .L2z_rem

    # ---------------- Phase 3: w[i] += alpha * sum_j A[i][j]*x[j]
.L3_init:
    movq    56(%rsp), %r12      # r12 = w  (r14 still = x)
    vbroadcastsd %xmm0, %ymm0   # alpha in all lanes (xmm0 low still = alpha)
    xorq    %rsi, %rsi          # i = 0
.L3_i:
    movq    %rbp, %rax
    imulq   %rsi, %rax
    leaq    (%rbx,%rax,8), %rdx # rdx = &A[i][0]
    vxorpd  %ymm3, %ymm3, %ymm3 # accumulator
    xorq    %rcx, %rcx          # j = 0
.L3_jvec:
    cmpq    %r8, %rcx
    jae     .L3_hsum
    vmovupd (%rdx,%rcx,8), %ymm4
    vmovupd (%r14,%rcx,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $4, %rcx
    jmp     .L3_jvec
.L3_hsum:
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3 # xmm3 low = partial dot product
.L3_jrem:
    cmpq    %rbp, %rcx
    jae     .L3_store
    vmovsd  (%rdx,%rcx,8), %xmm4
    vmovsd  (%r14,%rcx,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    incq    %rcx
    jmp     .L3_jrem
.L3_store:
    vmulsd  %xmm0, %xmm3, %xmm3 # alpha * dot
    vmovsd  (%r12,%rsi,8), %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r12,%rsi,8)
    incq    %rsi
    cmpq    %rbp, %rsi
    jb      .L3_i

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
