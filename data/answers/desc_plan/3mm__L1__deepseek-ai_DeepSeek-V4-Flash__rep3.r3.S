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

    # Load stack arguments (after return addr + 6 saved regs = 56 bytes)
    movq    56(%rsp), %r12  # A
    movq    64(%rsp), %r13  # B
    movq    72(%rsp), %r14  # F
    movq    80(%rsp), %r15  # C
    movq    88(%rsp), %rbx  # D
    movq    96(%rsp), %rbp  # G

    # Save important values that we'll need later
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # We'll keep ni in a callee-saved register
    pushq   %rdi            # save ni
    pushq   %rsi            # save nj
    pushq   %rcx            # save nl

    # ------------------------------------------------------------
    # 1)  E = A * B   (ni x nj, inner nk)
    #    E is in %r9, A in %r12, B in %r13
    #    args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm
    # ------------------------------------------------------------
    xorl    %eax, %eax      # i = 0
.L_E_i_loop:
    cmpq    %rdi, %rax
    jge     .L_E_done

    xorl    %r11d, %r11d    # j = 0
.L_E_j_loop:
    cmpq    %rsi, %r11
    jge     .L_E_next_i

    # Check if we can do 4-wide vector (j + 3 < nj)
    leaq    3(%r11), %r10
    cmpq    %rsi, %r10
    jge     .L_E_j_scalar

    # Vectorized 4 columns
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %ecx, %ecx      # k = 0
.L_E_k_vec:
    cmpq    %rdx, %rcx
    jge     .L_E_store_vec

    # A[i*nk + k]
    movq    %rax, %r10
    imulq   %rdx, %r10
    addq    %rcx, %r10
    vbroadcastsd (%r12,%r10,8), %ymm1

    # B[k*nj + j .. j+3]
    movq    %rcx, %r10
    imulq   %rsi, %r10
    addq    %r11, %r10
    vmovupd (%r13,%r10,8), %ymm2

    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    incq    %rcx
    jmp     .L_E_k_vec

.L_E_store_vec:
    # store to E[i*nj + j .. j+3]
    movq    %rax, %r10
    imulq   %rsi, %r10
    addq    %r11, %r10
    vmovupd %ymm0, (%r9,%r10,8)
    addq    $4, %r11
    jmp     .L_E_j_loop

.L_E_j_scalar:
.L_E_j_scalar_loop:
    cmpq    %rsi, %r11
    jge     .L_E_next_i

    # compute dot product for (i,j)
    xorl    %ecx, %ecx
    vxorpd  %xmm0, %xmm0, %xmm0
.L_E_k_scalar:
    cmpq    %rdx, %rcx
    jge     .L_E_store_scalar

    movq    %rax, %r10
    imulq   %rdx, %r10
    addq    %rcx, %r10
    vmovsd  (%r12,%r10,8), %xmm1

    movq    %rcx, %r10
    imulq   %rsi, %r10
    addq    %r11, %r10
    vmovsd  (%r13,%r10,8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %rcx
    jmp     .L_E_k_scalar

.L_E_store_scalar:
    movq    %rax, %r10
    imulq   %rsi, %r10
    addq    %r11, %r10
    vmovsd  %xmm0, (%r9,%r10,8)
    incq    %r11
    jmp     .L_E_j_scalar_loop

.L_E_next_i:
    incq    %rax
    jmp     .L_E_i_loop
.L_E_done:

    # ------------------------------------------------------------
    # 2)  F = C * D   (nj x nl, inner nm)
    #    C in %r15, D in %rbx, F in %r14
    #    rows = nj, cols = nl, inner = nm
    # ------------------------------------------------------------
    # Restore nj and nl, keep ni
    movq    8(%rsp), %rsi   # nj
    movq    16(%rsp), %rcx  # nl
    movq    %r8, %rdx       # nm

    xorl    %eax, %eax      # i = 0
.L_F_i_loop:
    cmpq    %rsi, %rax
    jge     .L_F_done

    xorl    %r11d, %r11d    # j = 0
.L_F_j_loop:
    cmpq    %rcx, %r11
    jge     .L_F_next_i

    # vector 4 wide if possible
    leaq    3(%r11), %r10
    cmpq    %rcx, %r10
    jge     .L_F_j_scalar

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r8d, %r8d      # k = 0
.L_F_k_vec:
    cmpq    %rdx, %r8
    jge     .L_F_store_vec

    # C[i*nm + k]
    movq    %rax, %r10
    imulq   %rdx, %r10
    addq    %r8, %r10
    vbroadcastsd (%r15,%r10,8), %ymm1

    # D[k*nl + j .. j+3]
    movq    %r8, %r10
    imulq   %rcx, %r10
    addq    %r11, %r10
    vmovupd (%rbx,%r10,8), %ymm2

    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    incq    %r8
    jmp     .L_F_k_vec

.L_F_store_vec:
    movq    %rax, %r10
    imulq   %rcx, %r10
    addq    %r11, %r10
    vmovupd %ymm0, (%r14,%r10,8)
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

    movq    %rax, %r10
    imulq   %rdx, %r10
    addq    %r8, %r10
    vmovsd  (%r15,%r10,8), %xmm1

    movq    %r8, %r10
    imulq   %rcx, %r10
    addq    %r11, %r10
    vmovsd  (%rbx,%r10,8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %r8
    jmp     .L_F_k_scalar

.L_F_store_scalar:
    movq    %rax, %r10
    imulq   %rcx, %r10
    addq    %r11, %r10
    vmovsd  %xmm0, (%r14,%r10,8)
    incq    %r11
    jmp     .L_F_j_scalar_loop

.L_F_next_i:
    incq    %rax
    jmp     .L_F_i_loop
.L_F_done:

    # ------------------------------------------------------------
    # 3)  G = E * F   (ni x nl, inner nj)
    #    E in r9, F in r14, G in rbp
    #    rows = ni, cols = nl, inner = nj
    # ------------------------------------------------------------
    # Restore ni, nj, nl
    movq    0(%rsp), %rdi   # ni
    movq    8(%rsp), %rsi   # nj
    movq    16(%rsp), %rcx  # nl

    xorl    %eax, %eax      # i = 0
.L_G_i_loop:
    cmpq    %rdi, %rax
    jge     .L_G_done

    xorl    %r11d, %r11d    # j = 0
.L_G_j_loop:
    cmpq    %rcx, %r11
    jge     .L_G_next_i

    leaq    3(%r11), %r10
    cmpq    %rcx, %r10
    jge     .L_G_j_scalar

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %edx, %edx      # k = 0
.L_G_k_vec:
    cmpq    %rsi, %rdx
    jge     .L_G_store_vec

    # E[i*nj + k]
    movq    %rax, %r10
    imulq   %rsi, %r10
    addq    %rdx, %r10
    vbroadcastsd (%r9,%r10,8), %ymm1

    # F[k*nl + j .. j+3]
    movq    %rdx, %r10
    imulq   %rcx, %r10
    addq    %r11, %r10
    vmovupd (%r14,%r10,8), %ymm2

    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    incq    %rdx
    jmp     .L_G_k_vec

.L_G_store_vec:
    movq    %rax, %r10
    imulq   %rcx, %r10
    addq    %r11, %r10
    vmovupd %ymm0, (%rbp,%r10,8)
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

    movq    %rax, %r10
    imulq   %rsi, %r10
    addq    %rdx, %r10
    vmovsd  (%r9,%r10,8), %xmm1

    movq    %rdx, %r10
    imulq   %rcx, %r10
    addq    %r11, %r10
    vmovsd  (%r14,%r10,8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %rdx
    jmp     .L_G_k_scalar

.L_G_store_scalar:
    movq    %rax, %r10
    imulq   %rcx, %r10
    addq    %r11, %r10
    vmovsd  %xmm0, (%rbp,%r10,8)
    incq    %r11
    jmp     .L_G_j_scalar_loop

.L_G_next_i:
    incq    %rax
    jmp     .L_G_i_loop
.L_G_done:

    # Restore saved values
    addq    $24, %rsp       # remove the 3 saved values
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
