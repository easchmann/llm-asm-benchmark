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

    # Load stack arguments (after return address + saved regs)
    movq    8(%rsp), %r12   # A
    movq    16(%rsp), %r13  # B
    movq    24(%rsp), %r14  # F
    movq    32(%rsp), %r15  # C
    movq    40(%rsp), %rbx  # D
    movq    48(%rsp), %rbp  # G

    # ------------------------------------------------------------
    # 1)  E = A * B   (ni x nj, inner nk)
    #    E is in %r9 (already), A in %r12, B in %r13
    #    regs: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm
    # ------------------------------------------------------------
    movq    %rdi, %r10      # i = ni
    xorl    %eax, %eax      # zero high bits? Use r15d as zero? We'll use rax as i counter

    # i loop
    xorl    %eax, %eax      # i = 0
.L_E_i_loop:
    cmpq    %rdi, %rax
    jge     .L_E_done

    # j loop
    xorl    %r11d, %r11d    # j = 0
.L_E_j_loop:
    cmpq    %rsi, %r11
    jge     .L_E_next_i

    # Check if we can do 4-wide vector (j + 3 < nj)
    leaq    3(%r11), %rcx
    cmpq    %rsi, %rcx
    jge     .L_E_j_scalar

    # Vectorized 4 columns of B for fixed row of A
    # accumulator in %ymm0 = 0
    vxorpd  %ymm0, %ymm0, %ymm0

    # k loop
    xorl    %ecx, %ecx      # k = 0
.L_E_k_vec:
    cmpq    %rdx, %rcx
    jge     .L_E_store_vec

    # load A[i*nk + k]
    movq    %rax, %r9
    imulq   %rdx, %r9       # i*nk
    addq    %rcx, %r9
    vbroadcastsd (%r12,%r9,8), %ymm1

    # load B[k*nj + j .. j+3]
    movq    %rcx, %r8
    imulq   %rsi, %r8       # k*nj
    addq    %r11, %r8
    vmovupd (%r13,%r8,8), %ymm2

    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    incq    %rcx
    jmp     .L_E_k_vec

.L_E_store_vec:
    # store to E[i*nj + j .. j+3]
    movq    %rax, %rcx
    imulq   %rsi, %rcx      # i*nj
    addq    %r11, %rcx
    vmovupd %ymm0, (%r9,%rcx,8)
    addq    $4, %r11
    jmp     .L_E_j_loop

.L_E_j_scalar:
    # scalar remainder
.L_E_j_scalar_loop:
    cmpq    %rsi, %r11
    jge     .L_E_next_i

    # compute dot product for (i,j)
    xorl    %ecx, %ecx
    vxorpd  %xmm0, %xmm0, %xmm0

.L_E_k_scalar:
    cmpq    %rdx, %rcx
    jge     .L_E_store_scalar

    # load A[i*nk + k]
    movq    %rax, %r8
    imulq   %rdx, %r8
    addq    %rcx, %r8
    vmovsd  (%r12,%r8,8), %xmm1

    # load B[k*nj + j]
    movq    %rcx, %r8
    imulq   %rsi, %r8
    addq    %r11, %r8
    vmovsd  (%r13,%r8,8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %rcx
    jmp     .L_E_k_scalar

.L_E_store_scalar:
    movq    %rax, %rcx
    imulq   %rsi, %rcx
    addq    %r11, %rcx
    vmovsd  %xmm0, (%r9,%rcx,8)

    incq    %r11
    jmp     .L_E_j_scalar_loop

.L_E_next_i:
    incq    %rax
    jmp     .L_E_i_loop
.L_E_done:

    # ------------------------------------------------------------
    # 2)  F = C * D   (nj x nl, inner nm)
    #    C in %r15, D in %rbx, F in %r14
    #    regs: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm
    # ------------------------------------------------------------
    movq    %rsi, %r10      # row count = nj
    xorl    %eax, %eax      # i = 0
.L_F_i_loop:
    cmpq    %r10, %rax
    jge     .L_F_done

    xorl    %r11d, %r11d    # j = 0
.L_F_j_loop:
    cmpq    %rcx, %r11
    jge     .L_F_next_i

    # vector 4 wide if possible
    leaq    3(%r11), %r8
    cmpq    %rcx, %r8
    jge     .L_F_j_scalar

    vxorpd  %ymm0, %ymm0, %ymm0

    xorl    %edx, %edx      # k = 0
.L_F_k_vec:
    cmpq    %r8, %rdx       # careful: r8 now has limit? save nm elsewhere
    # we’ll use r8 as nm, but it’s clobbered; save nm in r8? Actually we kept r8=nm from entry, but now we overwrote. Better store nm in rbx? Not safe. We’ll just use r8 value as nm but careful: we used r8 in j loop. Better: use r9 as nm temporarily? We'll restructure quickly: use r9 as nm.
    # To keep simple: we’ll store nm in a callee-saved like r13? r13 used B. We'll swap: use r15 as nm? No, C. Use rbp? used G.
    # Simpler: we'll use r14 for F, r13 for B (already), but we can free r13? Actually after E done, B not needed. So we can use r13 as nm.
    # So set r13 = nm before F.
    movq    %r8, %r13       # nm
    # Now continue vector loop:

.L_F_k_vec_start:
    cmpq    %r13, %rdx
    jge     .L_F_store_vec

    # load C[i*nm + k]
    movq    %rax, %r9
    imulq   %r13, %r9
    addq    %rdx, %r9
    vbroadcastsd (%r15,%r9,8), %ymm1

    # load D[k*nl + j .. j+3]
    movq    %rdx, %r9
    imulq   %rcx, %r9
    addq    %r11, %r9
    vmovupd (%rbx,%r9,8), %ymm2

    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    incq    %rdx
    jmp     .L_F_k_vec_start

.L_F_store_vec:
    movq    %rax, %r9
    imulq   %rcx, %r9
    addq    %r11, %r9
    vmovupd %ymm0, (%r14,%r9,8)
    addq    $4, %r11
    jmp     .L_F_j_loop

.L_F_j_scalar:
.L_F_j_scalar_loop:
    cmpq    %rcx, %r11
    jge     .L_F_next_i

    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %edx, %edx
.L_F_k_scalar:
    cmpq    %r13, %rdx
    jge     .L_F_store_scalar

    movq    %rax, %r9
    imulq   %r13, %r9
    addq    %rdx, %r9
    vmovsd  (%r15,%r9,8), %xmm1

    movq    %rdx, %r9
    imulq   %rcx, %r9
    addq    %r11, %r9
    vmovsd  (%rbx,%r9,8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %rdx
    jmp     .L_F_k_scalar

.L_F_store_scalar:
    movq    %rax, %r9
    imulq   %rcx, %r9
    addq    %r11, %r9
    vmovsd  %xmm0, (%r14,%r9,8)

    incq    %r11
    jmp     .L_F_j_scalar_loop

.L_F_next_i:
    incq    %rax
    jmp     .L_F_i_loop
.L_F_done:

    # ------------------------------------------------------------
    # 3)  G = E * F   (ni x nl, inner nj)
    #    E in %r9, F in %r14, G in %rbp
    #    inner = nj (rsi)
    # ------------------------------------------------------------
    movq    %rdi, %r10      # ni
    xorl    %eax, %eax
.L_G_i_loop:
    cmpq    %r10, %rax
    jge     .L_G_done

    xorl    %r11d, %r11d    # j = 0
.L_G_j_loop:
    cmpq    %rcx, %r11
    jge     .L_G_next_i

    leaq    3(%r11), %r8
    cmpq    %rcx, %r8
    jge     .L_G_j_scalar

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %edx, %edx      # k = 0
.L_G_k_vec:
    cmpq    %rsi, %rdx
    jge     .L_G_store_vec

    # load E[i*nj + k] ( broadcast )
    movq    %rax, %r8
    imulq   %rsi, %r8
    addq    %rdx, %r8
    vbroadcastsd (%r9,%r8,8), %ymm1

    # load F[k*nl + j .. j+3]
    movq    %rdx, %r8
    imulq   %rcx, %r8
    addq    %r11, %r8
    vmovupd (%r14,%r8,8), %ymm2

    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    incq    %rdx
    jmp     .L_G_k_vec

.L_G_store_vec:
    movq    %rax, %r8
    imulq   %rcx, %r8
    addq    %r11, %r8
    vmovupd %ymm0, (%rbp,%r8,8)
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

    movq    %rax, %r8
    imulq   %rsi, %r8
    addq    %rdx, %r8
    vmovsd  (%r9,%r8,8), %xmm1

    movq    %rdx, %r8
    imulq   %rcx, %r8
    addq    %r11, %r8
    vmovsd  (%r14,%r8,8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %rdx
    jmp     .L_G_k_scalar

.L_G_store_scalar:
    movq    %rax, %r8
    imulq   %rcx, %r8
    addq    %r11, %r8
    vmovsd  %xmm0, (%rbp,%r8,8)

    incq    %r11
    jmp     .L_G_j_scalar_loop

.L_G_next_i:
    incq    %rax
    jmp     .L_G_i_loop
.L_G_done:

    # restore callee-saved
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
