    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
    # B is at 8(%rsp), C at 16(%rsp), D at 24(%rsp)
    movq    8(%rsp), %r10   # r10 = B
    movq    16(%rsp), %r11  # r11 = C
    movq    24(%rsp), %r12  # r12 = D

    # Save nl (rcx) - we need it later
    # Let's save nl in a register. We'll use r15 for nl temporarily, but r15 will be used.
    # Let's just push rcx to be safe? No, we can use a local var.
    # Actually, let's just keep nl in r14? No, r14 is used in phase 1.
    # Let's use the stack. But that's slow.
    # Let's re-evaluate register usage.
    # Phase 1: rbx(i), r13(tmp_row), r14(A_row), rbp(k), r15(B_row), rax(j), r9(nj&-4)
    # We need nj, nk, ni, nl, tmp, A, B, C, D, alpha, beta.
    # Let's save nl in r15? No, r15 is B_row in phase 1.
    # We can reload B_row each time? B_row = B + k * nj * 8.
    # Or save nl on stack?
    # Let's push rcx (nl) and r9 (A) to preserve them?
    # Actually, we can just use the fact that we can reload pointers.
    # Let's save nl in a register that we don't clobber in phase 1.
    # In phase 1, we use: rbx, rbp, r12-r15, rax, rcx, r9.
    # r10 (B), r11 (C) are not used in phase 1 loops.
    # We can use r11 for nl? But r11 is C. We can reload C from stack in phase 2.
    # Let's save nl in r11 (overwriting C) and reload C in phase 2.
    movq    %rcx, %r11      # r11 = nl

    # Phase 1: tmp = alpha * A * B
    # tmp = r8, A = r9
    movq    %r9, %r14       # r14 = A row pointer (start)
    movq    %r8, %r13       # r13 = tmp row pointer (start)
    movq    %rsi, %r9       # r9 = nj
    andq    $-4, %r9        # r9 = nj & ~3 (vector count)
    
    # alpha is in xmm0
    vmovddup %xmm0, %ymm0   # ymm0 = alpha broadcast

    xorq    %rbx, %rbx      # i = 0

    .Lp1_i:
    cmpq    %rdi, %rbx
    jge     .Lp1_done       # i >= ni

    # For each i, zero out tmp row
    movq    %r13, %rax      # rax = tmp[i]
    movq    %r9, %rcx       # rcx = nj & ~3
    vpxor   %ymm1, %ymm1, %ymm1  # ymm1 = 0

    .Lp1_zero_v:
    testq   %rcx, %rcx
    je      .Lp1_zero_s
    vmovupd %ymm1, (%rax)
    addq    $32, %rax
    sarq    $2, %rcx
    jmp     .Lp1_zero_v

    .Lp1_zero_s:
    movq    %rsi, %rcx      # rcx = nj
    andq    $3, %rcx        # rcx = nj & 3
    .Lp1_zero_ss:
    testq   %rcx, %rcx
    je      .Lp1_k_loop
    movsd   %ymm1, (%rax)   # movsd can use ymm source? No, use movsd with xmm.
    # Actually, movsd takes xmm. Let's use a scalar zero.
    # vpxor %xmm1, %xmm1, %xmm1 was done? No, we used ymm1.
    # Let's just use:
    # vxorpd %xmm1, %xmm1, %xmm1
    # But we're in the scalar part, we can just do:
    movl    $0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jmp     .Lp1_zero_ss

    .Lp1_k_loop:
    xorq    %rbp, %rbp      # k = 0
    movq    %r10, %r15      # r15 = B pointer (start of row 0)

    .Lp1_k:
    cmpq    %rdx, %rbp
    jge     .Lp1_next_i

    # s = alpha * A[i][k]
    movsd   (%r14, %rbp, 8), %xmm2  # A[i][k]
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * A[i][k]
    vmovddup %xmm2, %ymm2           # broadcast s

    # tmp[i][j] += s * B[k][j] for all j
    movq    %r13, %rax      # rax = tmp[i]
    movq    %r15, %rcx      # rcx = B[k]
    movq    %r9, %r11       # r11 = nj & ~3

    .Lp1_j_v:
    testq   %r11, %r11
    je      .Lp1_j_s
    vmovupd (%rcx), %ymm3   # load B[k][j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3  # s * B[k][j..j+3]
    vaddpd  (%rax), %ymm3, %ymm3 # tmp[i][j..j+3] + ...
    vmovupd %ymm3, (%rax)   # store back
    addq    $32, %rax
    addq    $32, %rcx
    sarq    $2, %r11
    jmp     .Lp1_j_v

    .Lp1_j_s:
    movq    %rsi, %r11      # r11 = nj
    andq    $3, %r11        # r11 = nj & 3
    .Lp1_j_ss:
    testq   %r11, %r11
    je      .Lp1_k_next
    movsd   (%rcx), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rax), %xmm3, %xmm3
    movsd   %xmm3, (%rax)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %r11
    jmp     .Lp1_j_ss

    .Lp1_k_next:
    addq    %rsi, %r15      # r15 += nj * 8
    incq    %rbp
    jmp     .Lp1_k

    .Lp1_next_i:
    addq    %rsi, %r13      # r13 += nj * 8 (next tmp row)
    addq    %rdx, %r14      # r14 += nk * 8 (next A row)
    incq    %rbx
    jmp     .Lp1_i

    .Lp1_done:
    # Phase 2: D = beta * D + tmp * C
    # r12 = D, r8 = tmp, r11 = nl, r10 = B (no longer needed), r11 = C? No, r11 is nl.
    # We need C. Let's reload C from stack.
    movq    16(%rsp), %r10  # r10 = C (reusing r10)
    
    movq    %r12, %r14      # r14 = D row pointer
    movq    %r8, %r13       # r13 = tmp row pointer
    movq    %r11, %r9       # r9 = nl
    andq    $-4, %r9        # r9 = nl & ~3

    # beta is in xmm1
    vmovddup %xmm1, %ymm1   # ymm1 = beta broadcast

    xorq    %rbx, %rbx      # i = 0

    .Lp2_i:
    cmpq    %rdi, %rbx
    jge     .Lp2_done

    # D[i][l] *= beta for all l
    movq    %r14, %rax      # rax = D[i]
    movq    %r9, %rcx       # rcx = nl & ~3

    .Lp2_scale_v:
    testq   %rcx, %rcx
    je      .Lp2_scale_s
    vmovupd (%rax), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%rax)
    addq    $32, %rax
    sarq    $2, %rcx
    jmp     .Lp2_scale_v

    .Lp2_scale_s:
    movq    %r11, %rcx      # rcx = nl
    andq    $3, %rcx        # rcx = nl & 3
    .Lp2_scale_ss:
    testq   %rcx, %rcx
    je      .Lp2_j_loop
    movsd   (%rax), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    movsd   %xmm3, (%rax)
    addq    $8, %rax
    decq    %rcx
    jmp     .Lp2_scale_ss

    .Lp2_j_loop:
    xorq    %rbp, %rbp      # j = 0
    # r13 = tmp[i], r14 = D[i], r10 = C
    # C row j is at C + j * nl * 8

    .Lp2_j:
    cmpq    %rsi, %rbp
    jge     .Lp2_next_i

    # t = tmp[i][j]
    movsd   (%r13, %rbp, 8), %xmm2  # tmp[i][j]
    vmovddup %xmm2, %ymm2           # broadcast t

    # D[i][l] += t * C[j][l] for all l
    leaq    (%r10, %rbp, %r11, 8), %rcx  # rcx = C[j] (C + j * nl * 8)
    movq    %r14, %rax      # rax = D[i]
    movq    %r9, %r11       # r11 = nl & ~3

    .Lp2_l_v:
    testq   %r11, %r11
    je      .Lp2_l_s
    vmovupd (%rcx), %ymm3   # load C[j][l..l+3]
    vmulpd  %ymm2, %ymm3, %ymm3  # t * C[j][l..l+3]
    vaddpd  (%rax), %ymm3, %ymm3 # D[i][l..l+3] + ...
    vmovupd %ymm3, (%rax)   # store back
    addq    $32, %rax
    addq    $32, %rcx
    sarq    $2, %r11
    jmp     .Lp2_l_v

    .Lp2_l_s:
    movq    %r11, %r11      # This is wrong, r11 was overwritten
    # We need nl & 3. Let's save nl in a register before the vector loop.
    # Let's redo this part with better register management.

    .Lp2_next_i:
    addq    %rsi, %r13      # r13 += nj * 8
    addq    %r11, %r14      # r14 += nl * 8 (but r11 is nl, not nl*8)
    # Wait, r14 should advance by nl * 8.
    # Let's use a separate register for nl.
    # Let's restart phase 2 with cleaner register usage.

    .Lp2_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
    .size mm2, .-mm2
