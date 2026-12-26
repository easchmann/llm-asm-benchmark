.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load B, C, D from stack (after 6 pushes, they are at 56, 64, 72(%rsp))
    movq    56(%rsp), %r10        # B
    movq    64(%rsp), %r11        # C
    movq    72(%rsp), %r12        # D

    # alpha in xmm0, beta in xmm1. Broadcast beta to ymm3 for vector scaling.
    vbroadcastsd    %xmm1, %ymm3          # ymm3 = beta

    # ----------------------------------------------------------------------
    # Phase 1: tmp = alpha * A * B
    # tmp (r8) is ni x nj, A (r9) is ni x nk, B (r10) is nk x nj
    # ----------------------------------------------------------------------
    movq    %r8, %r13                   # r13 = current row of tmp
    movq    %r9, %r14                   # r14 = current row of A

    # nj4 = nj & -4 (vector loop bound)
    movq    %rsi, %r9
    andq    $-4, %r9                    # r9 = nj4

    xorq    %rbx, %rbx                  # i = 0
.L_i_loop1:
    # Zero the tmp row (vector part)
    vxorpd  %ymm4, %ymm4, %ymm4         # ymm4 = 0
    xorq    %rax, %rax                  # j = 0
    testq   %r9, %r9
    jz      .L_zero_scalar1
.L_zero_vec1:
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jne     .L_zero_vec1
.L_zero_scalar1:
    # Scalar tail zeroing
    movq    %r9, %rax                   # j = nj4
    cmpq    %rsi, %rax
    je      .L_k_loop1
.L_zero_scalar_loop1:
    vmovq   %xmm4, (%r13,%rax,8)        # store scalar zero
    incq    %rax
    cmpq    %rsi, %rax
    jne     .L_zero_scalar_loop1

    # k loop
    xorq    %rbp, %rbp                  # k = 0
    movq    %r10, %r15                  # r15 = current row of B (starts at B base)
.L_k_loop1:
    # s = alpha * A[i][k]
    vmovsd  (%r14,%rbp,8), %xmm2        # load A[i][k]
    vmulsd  %xmm0, %xmm2, %xmm2         # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2           # ymm2 = broadcast(s)

    # j loop (vector)
    xorq    %rax, %rax
    testq   %r9, %r9
    jz      .L_j_scalar1
.L_j_vec1:
    vmovupd (%r15,%rax,8), %ymm4        # load B[k][j]
    vmovupd (%r13,%rax,8), %ymm5        # load tmp[i][j]
    vmulpd  %ymm2, %ymm4, %ymm4         # ymm4 = B * s
    vaddpd  %ymm4, %ymm5, %ymm5         # ymm5 = tmp + ...
    vmovupd %ymm5, (%r13,%rax,8)        # store tmp
    addq    $4, %rax
    cmpq    %r9, %rax
    jne     .L_j_vec1
.L_j_scalar1:
    # Scalar tail
    movq    %r9, %rax                   # j = nj4
    cmpq    %rsi, %rax
    je      .L_k_inc1
.L_j_scalar_loop1:
    vmovsd  (%r15,%rax,8), %xmm4        # load B[k][j]
    vmulsd  %xmm2, %xmm4, %xmm4         # xmm4 = B * s
    vaddsd  (%r13,%rax,8), %xmm4, %xmm4 # xmm4 = tmp + ...
    vmovsd  %xmm4, (%r13,%rax,8)        # store tmp
    incq    %rax
    cmpq    %rsi, %rax
    jne     .L_j_scalar_loop1
.L_k_inc1:
    incq    %rbp
    # Advance B row pointer by 8*nj
    leaq    (%r15,%rsi,8), %r15         # r15 += 8*nj
    cmpq    %rdx, %rbp
    jne     .L_k_loop1

    # Advance tmp and A row pointers for next i
    leaq    (%r13,%rsi,8), %r13         # r13 += 8*nj
    leaq    (%r14,%rdx,8), %r14         # r14 += 8*nk
    incq    %rbx
    cmpq    %rdi, %rbx
    jne     .L_i_loop1

    # ----------------------------------------------------------------------
    # Phase 2: D = beta * D + tmp * C
    # D (r12) is ni x nl, tmp (r8) is ni x nj, C (r11) is nj x nl
    # ----------------------------------------------------------------------
    movq    %r8, %r13                   # r13 = current row of tmp (reset to base)
    movq    %r12, %r14                  # r14 = current row of D

    # nl4 = nl & -4
    movq    %rcx, %r9
    andq    $-4, %r9                    # r9 = nl4

    xorq    %rbx, %rbx                  # i = 0
.L_i_loop2:
    # Scale D row by beta (vector part)
    xorq    %rax, %rax
    testq   %r9, %r9
    jz      .L_scale_scalar2
.L_scale_vec2:
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4         # ymm4 = D * beta
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jne     .L_scale_vec2
.L_scale_scalar2:
    movq    %r9, %rax
    cmpq    %rcx, %rax
    je      .L_j_loop2
.L_scale_scalar_loop2:
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    cmpq    %rcx, %rax
    jne     .L_scale_scalar_loop2

    # j loop
    xorq    %rbp, %rbp                  # j = 0
    movq    %r11, %r15                  # r15 = current row of C (starts at C base)
.L_j_loop2:
    # t = tmp[i][j]
    vmovsd  (%r13,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2           # ymm2 = broadcast(t)

    # l loop (vector)
    xorq    %rax, %rax
    testq   %r9, %r9
    jz      .L_l_scalar2
.L_l_vec2:
    vmovupd (%r15,%rax,8), %ymm4        # load C[j][l]
    vmovupd (%r14,%rax,8), %ymm5        # load D[i][l]
    vmulpd  %ymm2, %ymm4, %ymm4         # ymm4 = C * t
    vaddpd  %ymm4, %ymm5, %ymm5         # ymm5 = D + ...
    vmovupd %ymm5, (%r14,%rax,8)        # store D
    addq    $4, %rax
    cmpq    %r9, %rax
    jne     .L_l_vec2
.L_l_scalar2:
    movq    %r9, %rax
    cmpq    %rcx, %rax
    je      .L_j_inc2
.L_l_scalar_loop2:
    vmovsd  (%r15,%rax,8), %xmm4        # load C[j][l]
    vmulsd  %xmm2, %xmm4, %xmm4         # xmm4 = C * t
    vaddsd  (%r14,%rax,8), %xmm4, %xmm4 # xmm4 = D + ...
    vmovsd  %xmm4, (%r14,%rax,8)        # store D
    incq    %rax
    cmpq    %rcx, %rax
    jne     .L_l_scalar_loop2
.L_j_inc2:
    incq    %rbp
    # Advance C row pointer by 8*nl
    leaq    (%r15,%rcx,8), %r15         # r15 += 8*nl
    cmpq    %rsi, %rbp
    jne     .L_j_loop2

    # Advance tmp and D row pointers for next i
    leaq    (%r13,%rsi,8), %r13         # r13 += 8*nj
    leaq    (%r14,%rcx,8), %r14         # r14 += 8*nl
    incq    %rbx
    cmpq    %rdi, %rbx
    jne     .L_i_loop2

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size mm2, .-mm2
