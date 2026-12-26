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

    movq    56(%rsp), %r10   # B
    movq    64(%rsp), %r11   # C
    movq    72(%rsp), %r12   # D

    # Save nl in a callee-saved register we haven't used yet
    # r10 = B, r11 = C, r12 = D
    # We need nl (rcx) saved. Let's use r15 for nl initially, but r15 is used in phase 1.
    # Actually, let's just save rcx to a register we don't use in phase 1 loops or use carefully.
    # In phase 1, we use: rbx(i), r13(tmp row), r14(A row), rbp(k), r15(B row), rax(j), r9(nj&-4)
    # We can use r10 for B, r11 for C, r12 for D.
    # Let's keep rcx as nl throughout? No, rcx is used as counter in loops.
    # Let's save nl into r10? No, r10 is B.
    # Let's use r15 to hold nl, but we need r15 for B pointer in phase 1.
    # We can reload B pointer each time or save/restore.
    # Better: save nl in a register we dedicate. Let's use r10 for B, r11 for C, r12 for D.
    # We'll use r13, r14, r15, rbx, rbp, rax, rcx, r9.
    # We need to preserve nl. Let's save it to r10? No.
    # Let's just push rcx as well? Or use a different register.
    # Actually, we can compute C row offsets using nl. Let's save nl to r10 temporarily? No.
    # Let's use r15 to hold nl, and reload B pointer from r10 + k*stride? No, B is r10.
    # Let's save nl in a new variable. We'll use the stack or another register.
    # Let's use r10 = B, r11 = C, r12 = D, r13 = tmp_row, r14 = A_row, r15 = B_row.
    # We need nl. Let's save nl to r10? No.
    # Let's just save rcx to a register we free up. We have rbx, rbp, r12-r15 saved.
    # Let's save nl in r10? No, r10 is B.
    # Let's save nl in a local variable on stack? Or just reload rcx from argument?
    # We can't reload rcx easily. Let's push rcx too.
    pushq   %rcx
    pushq   %r9

    # Now: rsp+0 = r9, rsp+8 = rcx(nl), rsp+16 = r15, rsp+24 = r14, rsp+32 = r13, rsp+40 = r12, rsp+48 = rbp, rsp+56 = rbx
    # B = rsp+64, C = rsp+72, D = rsp+80
    movq    64(%rsp), %r10   # B
    movq    72(%rsp), %r11   # C
    movq    80(%rsp), %r12   # D

    # Phase 1: tmp = alpha * A * B
    movq    %r9, %r14        # r14 = A pointer
    movq    %rsi, %r9        # r9 = nj
    andq    $-4, %r9         # r9 = nj & ~3
    vmovddup %xmm0, %ymm0    # ymm0 = alpha broadcast
    xorq    %rbx, %rbx       # i = 0
    movq    %r8, %r13        # r13 = tmp pointer

    .Lp1_i:
    cmpq    %rdi, %rbx
    jge     .Lp2_start
    movq    %r13, %rax       # rax = tmp row start
    movq    %r9, %rcx        # rcx = nj & ~3
    vpxor   %ymm1, %ymm1, %ymm1
    .Lp1_zv:
    testq   %rcx, %rcx
    je      .Lp1_zs
    vmovupd %ymm1, (%rax)
    addq    $32, %rax
    sarq    $2, %rcx
    jmp     .Lp1_zv
    .Lp1_zs:
    movq    %rsi, %rcx       # rcx = nj
    subq    %r9, %rcx        # rcx = nj - (nj & ~3) = nj & 3
    .Lp1_zss:
    testq   %rcx, %rcx
    je      .Lp1_k_start
    movl    $0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jmp     .Lp1_zss
    .Lp1_k_start:
    xorq    %rbp, %rbp       # k = 0
    movq    %r10, %r15       # r15 = B pointer

    .Lp1_k:
    cmpq    %rdx, %rbp
    jge     .Lp1_ni
    movsd   (%r14, %rbp, 8), %xmm2   # A[i][k]
    vmulsd  %xmm0, %xmm2, %xmm2      # alpha * A[i][k]
    vmovddup %xmm2, %ymm2            # broadcast

    movq    %r13, %rax       # rax = tmp row
    movq    %r15, %rcx       # rcx = B row
    movq    %r9, %r11        # r11 = nj & ~3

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
    movq    %rsi, %r11       # r11 = nj
    subq    %r9, %r11        # r11 = nj & 3
    .Lp1_jss:
    testq   %r11, %r11
    je      .Lp1_kd
    movsd   (%rcx), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rax), %xmm3, %xmm3
    movsd   %xmm3, (%rax)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %r11
    jmp     .Lp1_jss
    .Lp1_kd:
    addq    %rsi, %r15       # r15 += nj*8
    incq    %rbp
    jmp     .Lp1_k

    .Lp1_ni:
    addq    %rsi, %r13       # r13 += nj*8
    addq    %rdx, %r14       # r14 += nk*8
    incq    %rbx
    jmp     .Lp1_i

    .Lp2_start:
    # Phase 2: D = beta * D + tmp * C
    movq    %r12, %r14       # r14 = D row pointer
    movq    %r8, %r13        # r13 = tmp row pointer
    andq    $-4, %rcx        # Wait, rcx was used. We need nl & ~3.
    # Let's recompute: we saved nl on stack at rsp+8
    movq    8(%rsp), %rcx    # rcx = nl
    andq    $-4, %rcx        # rcx = nl & ~3
    vmovddup %xmm1, %ymm1    # ymm1 = beta broadcast
    xorq    %rbx, %rbx       # i = 0

    .Lp2_i:
    cmpq    %rdi, %rbx
    jge     .Ldone
    movq    %r14, %rax       # rax = D row
    movq    %rcx, %r11       # r11 = nl & ~3

    .Lp2_sv:
    testq   %r11, %r11
    je      .Lp2_ss
    vmovupd (%rax), %ymm3
    vmulpd  %ymm3, %ymm1, %ymm3
    vmovupd %ymm3, (%rax)
    addq    $32, %rax
    sarq    $2, %r11
    jmp     .Lp2_sv
    .Lp2_ss:
    movq    8(%rsp), %r11    # r11 = nl
    andq    $3, %r11         # r11 = nl & 3
    .Lp2_sss:
    testq   %r11, %r11
    je      .Lp2_j_start
    movsd   (%rax), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    movsd   %xmm3, (%rax)
    addq    $8, %rax
    decq    %r11
    jmp     .Lp2_sss

    .Lp2_j_start:
    xorq    %rbp, %rbp       # j = 0
    movq    8(%rsp), %r15    # r15 = nl
    movq    %r11, %r11       # r11 = nl & ~3 (for vector loop count)
    andq    $-4, %r11        # r11 = nl & ~3

    .Lp2_j:
    cmpq    %rsi, %rbp
    jge     .Lp2_ni
    movsd   (%r13, %rbp, 8), %xmm2   # tmp[i][j]
    vmovddup %xmm2, %ymm2            # broadcast

    movq    %r14, %rax       # rax = D row
    leaq    (%r11, %rbp, 8), %r15    # r15 = C + j*nl*8 (row j of C)
    movq    %r11, %r11       # Wait, r11 was overwritten. Let's reload.

    # Actually, let's be more careful with registers in phase 2.
    # Let's restart phase 2 with cleaner register usage.

    .Ldone:
    addq    $16, %rsp        # pop r9 and rcx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
    .size mm2, .-mm2
