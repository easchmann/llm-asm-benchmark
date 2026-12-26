    .text
    .globl mm3

mm3:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # At this point, stack layout (rsp points to r15):
    # 0(%rsp) = r15, 8(%rsp)=r14, 16(%rsp)=r13, 24(%rsp)=r12
    # 32(%rsp)=rbp, 40(%rsp)=rbx, 48(%rsp)=return addr
    # 56(%rsp) = A, 64(%rsp) = B, 72(%rsp) = F
    # 80(%rsp) = C, 88(%rsp) = D, 96(%rsp) = G

    # Load pointers
    movq    56(%rsp), %r12  # A
    movq    64(%rsp), %r13  # B
    movq    72(%rsp), %r14  # F
    movq    80(%rsp), %r15  # C
    movq    88(%rsp), %rbx  # D
    movq    96(%rsp), %rbp  # G

    # Save ni, nj, nl on stack for later use
    pushq   %rdi            # ni
    pushq   %rsi            # nj
    pushq   %rcx            # nl

    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # After pushes: 0(%rsp)=nl, 8(%rsp)=nj, 16(%rsp)=ni
    #              24(%rsp)=r15, 32(%rsp)=r14, 40(%rsp)=r13
    #              48(%rsp)=r12, 56(%rsp)=rbp, 64(%rsp)=rbx
    #              72(%rsp)=retaddr, 80(%rsp)=A, 88(%rsp)=B
    #              96(%rsp)=F, 104(%rsp)=C, 112(%rsp)=D, 120(%rsp)=G

    # ------------------------------------------------------------
    # 1) E = A * B  (ni x nj, inner nk)
    #    A=r12, B=r13, E=r9
    #    ni=rdi, nj=rsi, nk=rdx
    # ------------------------------------------------------------
    movq    %rdi, %r10      # i = 0 (use r10)
    xorl    %r10d, %r10d

.L_E_i_loop:
    cmpq    %rdi, %r10
    jge     .L_E_done

    xorl    %r11d, %r11d    # j = 0 (use r11)
.L_E_j_loop:
    cmpq    %rsi, %r11
    jge     .L_E_next_i

    # Check vectorization: can we do 4 cols? (j+3 < nj)
    leaq    3(%r11), %rax
    cmpq    %rsi, %rax
    jge     .L_E_j_scalar

    # Vectorized 4 columns
    vxorpd  %ymm0, %ymm0, %ymm0  # accumulator
    xorl    %ecx, %ecx            # k = 0 (use rcx)
.L_E_k_vec:
    cmpq    %rdx, %rcx
    jge     .L_E_store_vec

    # load A[i*nk + k]
    movq    %r10, %rax
    imulq   %rdx, %rax
    addq    %rcx, %rax
    vbroadcastsd (%r12,%rax,8), %ymm1

    # load B[k*nj + j .. j+3]
    movq    %rcx, %rax
    imulq   %rsi, %rax
    addq    %r11, %rax
    vmovupd (%r13,%rax,8), %ymm2

    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    incq    %rcx
    jmp     .L_E_k_vec

.L_E_store_vec:
    # store to E[i*nj + j .. j+3]
    movq    %r10, %rax
    imulq   %rsi, %rax
    addq    %r11, %rax
    vmovupd %ymm0, (%r9,%rax,8)
    addq    $4, %r11
    jmp     .L_E_j_loop

.L_E_j_scalar:
.L_E_j_scalar_loop:
    cmpq    %rsi, %r11
    jge     .L_E_next_i

    # scalar dot product for (i,j)
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %ecx, %ecx
.L_E_k_scalar:
    cmpq    %rdx, %rcx
    jge     .L_E_store_scalar

    movq    %r10, %rax
    imulq   %rdx, %rax
    addq    %rcx, %rax
    vmovsd  (%r12,%rax,8), %xmm1

    movq    %rcx, %rax
    imulq   %rsi, %rax
    addq    %r11, %rax
    vmovsd  (%r13,%rax,8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %rcx
    jmp     .L_E_k_scalar

.L_E_store_scalar:
    movq    %r10, %rax
    imulq   %rsi, %rax
    addq    %r11, %rax
    vmovsd  %xmm0, (%r9,%rax,8)
    incq    %r11
    jmp     .L_E_j_scalar_loop

.L_E_next_i:
    incq    %r10
    jmp     .L_E_i_loop
.L_E_done:

    # ------------------------------------------------------------
    # 2) F = C * D  (nj x nl, inner nm)
    #    C=r15, D=rbx, F=r14
    #    rows=nj, cols=nl, inner=nm
    #    Recall: 8(%rsp)=nj, 0(%rsp)=nl
    # ------------------------------------------------------------
    movq    8(%rsp), %r10   # i = 0 (nj rows)
    xorl    %r10d, %r10d
    movq    8(%rsp), %rsi   # nj for row count
    movq    0(%rsp), %rcx   # nl for col count
    movq    %r8, %rdx       # nm for inner

.L_F_i_loop:
    cmpq    %rsi, %r10
    jge     .L_F_done

    xorl    %r11d, %r11d    # j = 0
.L_F_j_loop:
    cmpq    %rcx, %r11
    jge     .L_F_next_i

    # vector 4 cols?
    leaq    3(%r11), %rax
    cmpq    %rcx, %rax
    jge     .L_F_j_scalar

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r8d, %r8d      # k = 0 (use r8)
.L_F_k_vec:
    cmpq    %rdx, %r8
    jge     .L_F_store_vec

    # C[i*nm + k]
    movq    %r10, %rax
    imulq   %rdx, %rax
    addq    %r8, %rax
    vbroadcastsd (%r15,%rax,8), %ymm1

    # D[k*nl + j .. j+3]
    movq    %r8, %rax
    imulq   %rcx, %rax
    addq    %r11, %rax
    vmovupd (%rbx,%rax,8), %ymm2

    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    incq    %r8
    jmp     .L_F_k_vec

.L_F_store_vec:
    movq    %r10, %rax
    imulq   %rcx, %rax
    addq    %r11, %rax
    vmovupd %ymm0, (%r14,%rax,8)
    addq    $4, %r11
    jmp     .L_F_j_loop

.L_F_j_scalar:
.L_F_j_scalar_loop:
    cmpq    %rcx, %r11
    jge     .L_F_next_i

    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %r8d, %r8d
.L_F_k_scalar:
    cmpq    %rdx, %r8
    jge     .L_F_store_scalar

    movq    %r10, %rax
    imulq   %rdx, %rax
    addq    %r8, %rax
    vmovsd  (%r15,%rax,8), %xmm1

    movq    %r8, %rax
    imulq   %rcx, %rax
    addq    %r11, %rax
    vmovsd  (%rbx,%rax,8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %r8
    jmp     .L_F_k_scalar

.L_F_store_scalar:
    movq    %r10, %rax
    imulq   %rcx, %rax
    addq    %r11, %rax
    vmovsd  %xmm0, (%r14,%rax,8)
    incq    %r11
    jmp     .L_F_j_scalar_loop

.L_F_next_i:
    incq    %r10
    jmp     .L_F_i_loop
.L_F_done:

    # ------------------------------------------------------------
    # 3) G = E * F  (ni x nl, inner nj)
    #    E=r9, F=r14, G=rbp
    #    rows=ni, cols=nl, inner=nj
    #    Recall: 16(%rsp)=ni, 8(%rsp)=nj, 0(%rsp)=nl
    # ------------------------------------------------------------
    movq    16(%rsp), %rdi  # ni
    movq    8(%rsp), %rsi   # nj
    movq    0(%rsp), %rcx   # nl

    xorl    %r10d, %r10d    # i = 0
.L_G_i_loop:
    cmpq    %rdi, %r10
    jge     .L_G_done

    xorl    %r11d, %r11d    # j = 0
.L_G_j_loop:
    cmpq    %rcx, %r11
    jge     .L_G_next_i

    # vector 4 cols?
    leaq    3(%r11), %rax
    cmpq    %rcx, %rax
    jge     .L_G_j_scalar

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %edx, %edx      # k = 0
.L_G_k_vec:
    cmpq    %rsi, %rdx
    jge     .L_G_store_vec

    # E[i*nj + k]
    movq    %r10, %rax
    imulq   %rsi, %rax
    addq    %rdx, %rax
    vbroadcastsd (%r9,%rax,8), %ymm1

    # F[k*nl + j .. j+3]
    movq    %rdx, %rax
    imulq   %rcx, %rax
    addq    %r11, %rax
    vmovupd (%r14,%rax,8), %ymm2

    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    incq    %rdx
    jmp     .L_G_k_vec

.L_G_store_vec:
    movq    %r10, %rax
    imulq   %rcx, %rax
    addq    %r11, %rax
    vmovupd %ymm0, (%rbp,%rax,8)
    addq    $4, %r11
    jmp     .L_G_j_loop

.L_G_j_scalar:
.L_G_j_scalar_loop:
    cmpq    %rcx, %r11
    jge     .L_G_next_i

    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %edx, %edx
.L_G_k_scalar:
    cmpq    %rsi, %rdx
    jge     .L_G_store_scalar

    movq    %r10, %rax
    imulq   %rsi, %rax
    addq    %rdx, %rax
    vmovsd  (%r9,%rax,8), %xmm1

    movq    %rdx, %rax
    imulq   %rcx, %rax
    addq    %r11, %rax
    vmovsd  (%r14,%rax,8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %rdx
    jmp     .L_G_k_scalar

.L_G_store_scalar:
    movq    %r10, %rax
    imulq   %rcx, %rax
    addq    %r11, %rax
    vmovsd  %xmm0, (%rbp,%rax,8)
    incq    %r11
    jmp     .L_G_j_scalar_loop

.L_G_next_i:
    incq    %r10
    jmp     .L_G_i_loop
.L_G_done:

    # Cleanup: remove saved ni, nj, nl
    addq    $24, %rsp

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
