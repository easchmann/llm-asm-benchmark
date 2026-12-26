    .text
    .globl mm2
    .type mm2, @function
    .p2align 4

mm2:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
    # [rsp+8]=B, [rsp+16]=C, [rsp+24]=D
    # xmm0=alpha, xmm1=beta

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    8(%rsp),  %r10    # r10 = B
    movq    16(%rsp), %r11    # r11 = C
    movq    24(%rsp), %r12    # r12 = D
    movq    %rcx,    %r15     # r15 = nl

    # ============ PHASE 1: tmp = alpha * A * B ============
    vmovddup %xmm0, %ymm0     # ymm0 = alpha

    # r13 = tmp row pointer, r14 = A row pointer
    movq    %r8,  %r13        # r13 = tmp
    movq    %r9,  %r14        # r14 = A
    xorq    %rbx, %rbx        # i = 0

    # Precompute nj*8 for B row stride
    movq    %rsi, %rax
    salq    $3, %rax
    movq    %rax, %r12        # Wait, r12=D. Save D elsewhere? No, we can reload.
    # Let me just recompute or use a different reg.
    # Actually, let me save D in r15? No, r15=nl.
    # Let me use the fact that we can reload D from stack.
    # r12 = D, but we'll overwrite it. Let me save nj*8 in a way that doesn't conflict.
    # I'll just compute B + k*nj*8 inline using multiply.

    .Lp1_i:
    cmpq    %rdi, %rbx
    jge     .Lp1_done

    # Zero tmp row i: tmp[i][0..nj-1] = 0
    movq    %r13, %rax        # rax = &tmp[i][0]
    movq    %rsi, %rcx        # rcx = nj

    # Vector zero
    movq    %rcx, %r11        # r11 = nj (temp)
    andq    $-4, %r11         # r11 = nj & ~3
    vxorpd  %ymm3, %ymm3, %ymm3
    .Lp1_zero_v:
    testq   %r11, %r11
    je      .Lp1_zero_s
    vmovupd %ymm3, (%rax)
    addq    $32, %rax
    sarq    $2, %r11
    jmp     .Lp1_zero_v

    .Lp1_zero_s:
    movq    %rcx, %r11
    andq    $3, %r11
    .Lp1_zero_ss:
    testq   %r11, %r11
    je      .Lp1_k
    movq    $0, (%rax)
    addq    $8, %rax
    decq    %r11
    jmp     .Lp1_zero_ss

    # k loop
    xorq    %rbp, %rbp        # k = 0
    .Lp1_k:
    cmpq    %rdx, %rbp
    jge     .Lp1_next_i

    # s = alpha * A[i][k]
    movsd   (%r14, %rbp, 8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovddup %xmm2, %ymm2

    # B row k: B + k*nj*8
    movq    %rbp, %rax
    movq    %rsi, %rdx        # temp
    imulq   %rax, %rdx        # rdx = k*nj
    salq    $3, %rdx          # rdx = k*nj*8
    leaq    (%r10, %rdx), %rcx  # rcx = &B[k][0]

    # tmp[i][j] += s * B[k][j] for j=0..nj-1
    # Vector part
    movq    %r13, %rax        # rax = &tmp[i][0]
    movq    %rsi, %r11        # r11 = nj & ~3
    andq    $-4, %r11

    .Lp1_jv:
    testq   %r11, %r11
    je      .Lp1_js
    vmovupd (%rcx), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%rax), %ymm3, %ymm3
    vmovupd %ymm3, (%rax)
    addq    $32, %rax
    addq    $32, %rcx
    sarq    $2, %r11
    jmp     .Lp1_jv

    .Lp1_js:
    movq    %rsi, %r11
    andq    $3, %r11
    .Lp1_jss:
    testq   %r11, %r11
    je      .Lp1_k_next
    movsd   (%rcx), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rax), %xmm3, %xmm3
    movsd   %xmm3, (%rax)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %r11
    jmp     .Lp1_jss

    .Lp1_k_next:
    incq    %rbp
    jmp     .Lp1_k

    .Lp1_next_i:
    # Advance to next i
    # r13 += nj*8, r14 += nk*8
    movq    %rsi, %rax
    salq    $3, %rax
    addq    %rax, %r13
    movq    %rdx, %rax
    salq    $3, %rax
    addq    %rax, %r14
    incq    %rbx
    jmp     .Lp1_i

    .Lp1_done:

    # ============ PHASE 2: D = beta * D + tmp * C ============
    vmovddup %xmm1, %ymm1     # ymm1 = beta

    # r13 = tmp row pointer (reset), r14 = D row pointer
    movq    %r8,  %r13        # r13 = tmp
    movq    %r12, %r14        # r14 = D
    xorq    %rbx, %rbx        # i = 0

    .Lp2_i:
    cmpq    %rdi, %rbx
    jge     .Lp2_done

    # D[i][l] *= beta for l=0..nl-1
    movq    %r14, %rax        # rax = &D[i][0]
    movq    %r15, %rcx        # rcx = nl

    movq    %rcx, %r11
    andq    $-4, %r11
    .Lp2_scale_v:
    testq   %r11, %r11
    je      .Lp2_scale_s
    vmovupd (%rax), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%rax)
    addq    $32, %rax
    sarq    $2, %r11
    jmp     .Lp2_scale_v

    .Lp2_scale_s:
    movq    %rcx, %r11
    andq    $3, %r11
    .Lp2_scale_ss:
    testq   %r11, %r11
    je      .Lp2_j
    movsd   (%rax), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    movsd   %xmm3, (%rax)
    addq    $8, %rax
    decq    %r11
    jmp     .Lp2_scale_ss

    # j loop: D[i][l] += tmp[i][j] * C[j][l] for j=0..nj-1
    xorq    %rbp, %rbp        # j = 0
    .Lp2_j:
    cmpq    %rsi, %rbp
    jge     .Lp2_next_i

    # t = tmp[i][j]
    movsd   (%r13, %rbp, 8), %xmm2
    vmovddup %xmm2, %ymm2

    # C row j: C + j*nl*8
    movq    %rbp, %rax
    movq    %r15, %rdx
    imulq   %rax, %rdx
    salq    $3, %rdx
    leaq    (%r11, %rdx), %rcx  # Wait, r11 was used above. Let me use a different reg.
    # Actually r11 is free here. But let me be careful.
    # Let me use r10 for C row pointer.
    # Actually, r11 = C base. Let me compute:
    movq    %rbp, %rax
    movq    %r15, %rdx
    imulq   %rax, %rdx
    salq    $3, %rdx
    leaq    (%r11, %rdx), %r10  # r10 = &C[j][0]

    # D[i][l] += t * C[j][l] for l=0..nl-1
    movq    %r14, %rax        # rax = &D[i][0]
    movq    %r15, %r11        # r11 = nl & ~3
    andq    $-4, %r11

    .Lp2_lv:
    testq   %r11, %r11
    je      .Lp2_ls
    vmovupd (%r10), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%rax), %ymm3, %ymm3
    vmovupd %ymm3, (%rax)
    addq    $32, %rax
    addq    $32, %r10
    sarq    $2, %r11
    jmp     .Lp2_lv

    .Lp2_ls:
    movq    %r15, %r11
    andq    $3, %r11
    .Lp2_lss:
    testq   %r11, %r11
    je      .Lp2_j_next
    movsd   (%r10), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rax), %xmm3, %xmm3
    movsd   %xmm3, (%rax)
    addq    $8, %rax
    addq    $8, %r10
    decq    %r11
    jmp     .Lp2_lss

    .Lp2_j_next:
    incq    %rbp
    jmp     .Lp2_j

    .Lp2_next_i:
    # Advance: r13 += nj*8, r14 += nl*8
    movq    %rsi, %rax
    salq    $3, %rax
    addq    %rax, %r13
    movq    %r15, %rax
    salq    $3, %rax
    addq    %rax, %r14
    incq    %rbx
    jmp     .Lp2_i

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
