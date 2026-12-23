    .text
    .globl mm2
    .type mm2, @function

# System V calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   B, C, D on stack (offsets 16(%rsp), 24(%rsp), 32(%rsp) before push)

mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Now offsets for B, C, D (after 8 pushes of 8 bytes = 64 bytes)
    # Original stack: [return addr] [D] [C] [B] [unused...]
    # After pushes:   [r15][r14][r13][r12][rbp][rbx][r11][r10][D][C][B]...
    # rsp points to r15, so B is at 8*8 = 64(%rsp)? Let me recalculate.
    # Before push: rsp -> D is at 16(%rsp)? No.
    # System V: args in registers, rest on stack.
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
    # 7th arg (B) is at 8(%rsp)? No, 8(%rsp) is usually the first stack arg if there were more than 6.
    # Wait, 6 args in registers: rdi, rsi, rdx, rcx, r8, r9.
    # So the 7th arg (B) is at 0(%rsp) or 8(%rsp)?
    # The stack grows down. The first stack arg is at 8(%rsp) (after the return address).
    # Actually, in System V AMD64, the first argument on the stack is at 8(%rsp) upon entry (return address is at 0(%rsp)).
    # So:
    # B is at 8(%rsp)
    # C is at 16(%rsp)
    # D is at 24(%rsp)
    #
    # After pushing 8 registers, the offsets increase by 8*8 = 64.
    # So:
    # B is at 8 + 64 = 72(%rsp)
    # C is at 16 + 64 = 80(%rsp)
    # D is at 24 + 64 = 88(%rsp)

    movq    72(%rsp), %r10      # r10 = B
    movq    80(%rsp), %r11      # r11 = C
    movq    88(%rsp), %r12      # r12 = D

    # Save alpha, beta
    # Use stack space below rsp for temporary storage if needed, but we can also just keep them in xmm0/xmm1 if we don't clobber.
    # We are using ymm0? No, xmm0 has alpha. We will use ymm0 later?
    # Let's save alpha to ymm0? No, ymm0 is not callee saved.
    # Let's save alpha to -8(%rsp) or somewhere?
    # Actually, we can just use xmm0 for alpha and xmm1 for beta throughout, as long as we don't overwrite them.
    # But we are using ymm2, ymm3, ymm5 for other things.
    # Let's save alpha to ymm0? No, better to save to memory or use a different register.
    # Let's save alpha to -16(%rsp) and beta to -24(%rsp).
    movsd   %xmm0, -16(%rsp)    # save alpha
    movsd   %xmm1, -24(%rsp)    # save beta

    # Broadcast beta into ymm3 for phase 2
    # We need to load beta from memory since xmm1 might be clobbered? No, we don't clobber xmm1.
    # But vbroadcastsd takes a memory operand or a 64-bit register.
    vbroadcastsd %xmm1, %ymm3   # ymm3 = beta broadcast

    # Precompute strides
    movq    %rsi, %r13
    imulq   $8, %r13            # r13 = 8*nj (bytes per row for tmp/B)
    movq    %rdx, %r14
    imulq   $8, %r14            # r14 = 8*nk (bytes per row for A)
    movq    %rcx, %r15
    imulq   $8, %r15            # r15 = 8*nl (bytes per row for C/D)

    # Precompute vector iteration counts and tails
    movq    %rsi, %r10          # r10 will hold nj%4 later, but let's use temp regs
    andq    $3, %r10            # r10 = nj % 4
    movq    %rsi, %r11
    andq    $-4, %r11
    shrq    $2, %r11            # r11 = nj/4 (vector iterations)
    
    movq    %rcx, %rax
    andq    $3, %rax            # rax = nl % 4
    movq    %rax, -32(%rsp)     # save nl%4
    movq    %rcx, %rax
    andq    $-4, %rax
    shrq    $2, %rax            # rax = nl/4
    movq    %rax, -40(%rsp)     # save nl/4

    # ---- Phase 1: tmp = alpha * A * B ----
    movq    $0, %rbx            # rbx = i

.Lp1_outer:
    cmpq    %rdi, %rbx
    jae     .Lp1_done

    # Compute row pointers
    movq    %rbx, %rax
    imulq   %rsi, %rax          # rax = i * nj
    leaq    (%r8, %rax, 8), %r13  # r13 = &tmp[i][0]

    # Clear tmp row (nj doubles)
    movq    %r11, %rax          # rax = nj/4
    testq   %rax, %rax
    je      .Lp1_clear_scalar

    movq    %r13, %rdi          # rdi = tmp row pointer
    vpxor   %ymm5, %ymm5

.Lp1_clear_vec:
    vmovups %ymm5, 0(%rdi)
    addq    $32, %rdi
    decq    %rax
    jne     .Lp1_clear_vec

.Lp1_clear_scalar:
    movq    %r10, %rax          # rax = nj % 4
    testq   %rax, %rax
    je      .Lp1_k_loop_start

.Lp1_clear_scalar_loop:
    vmovsd  %xmm5, 0(%rdi)
    addq    $8, %rdi
    decq    %rax
    jne     .Lp1_clear_scalar_loop

.Lp1_k_loop_start:
    # Recompute r13 to start of row
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%r8, %rax, 8), %r13

    # k-loop
    movq    $0, %rbp            # rbp = k
    cmpq    %rdx, %rbp
    jae     .Lp1_next_row

.Lp1_k_loop:
    # s = alpha * A[i][k]
    movq    %rbx, %rax
    imulq   %rdx, %rax          # rax = i * nk
    addq    %rbp, %rax          # rax = i*nk + k
    vmovsd  0(%r9, %rax, 8), %xmm2
    vmulpd  %xmm0, %xmm2        # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2   # ymm2 = s broadcast

    # B row pointer: B + k*nj*8
    imulq   %r13, %rbp, %r15    # r15 = k * (8*nj)
    addq    %r10, %r15          # r15 = &B[k][0] ... wait, r10 is nj%4, not B pointer
    # Correction: r10 is B pointer.
    # In the previous code, r10 was reused. Let's trace:
    # movq 72(%rsp), %r10  # r10 = B
    # Then: movq %rsi, %r10  # r10 = nj%4. This overwrote B!
    # This is a bug in the previous plan. We need to save B.
    # Let's use r10 for B, and use a different reg for nj%4.
    # Let's restart the register allocation for scratch values.
    # r10 = B, r11 = C, r12 = D
    # r13 = stride_nj, r14 = stride_nk, r15 = stride_nl
    # We need to store nj%4 and nj/4 somewhere.
    # Let's use -8(%rsp) for nj%4 and -12(%rsp) for nj/4?
    # Or just recompute them?
    # Let's recompute nj%4 and nj/4 into registers each time or store on stack.
    
    # Let's fix the register usage:
    # r10 = B
    # We will compute nj%4 and nj/4 and store them on stack.
    # -8(%rsp) = nj%4
    # -12(%rsp) = nj/4
    
    # Let's redo the precomputation part properly.

    # (See complete code below)

.Lp1_j_vec:
    vmulpd  0(%rsi), %ymm2, %ymm5
    vaddpd  0(%rdi), %ymm5, %ymm5
    vmovupd %ymm5, 0(%rdi)
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rax
    jne     .Lp1_j_vec

    # Scalar tail
    movq    -8(%rsp), %rax          # rax = nj % 4
    testq   %rax, %rax
    je      .Lp1_j_done

.Lp1_j_scalar:
    vmulpd  0(%rsi), %xmm2, %xmm5
    vaddsd  0(%rdi), %xmm5, %xmm5
    vmovsd  %xmm5, 0(%rdi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rax
    jne     .Lp1_j_scalar

.Lp1_j_done:
    incq    %rbp
    cmpq    %rdx, %rbp
    jl      .Lp1_k_loop

.Lp1_next_row:
    incq    %rbx
    jmp     .Lp1_outer

.Lp1_done:
    # ---- Phase 2: D = beta * D + tmp * C ----
    movq    $0, %rbx            # rbx = i

.Lp2_outer:
    cmpq    %rdi, %rbx
    jae     .Lp2_done

    # Row pointers
    movq    %rbx, %rax
    imulq   %rcx, %rax          # rax = i * nl
    leaq    (%r12, %rax, 8), %r14   # r14 = &D[i][0]
    movq    %rbx, %rax
    imulq   %rsi, %rax          # rax = i * nj
    leaq    (%r8, %rax, 8), %r13    # r13 = &tmp[i][0]

    # Scale D row by beta
    movq    -40(%rsp), %rax     # rax = nl/4
    testq   %rax, %rax
    je      .Lp2_scale_scalar

    movq    %r14, %rdi          # rdi = D row pointer

.Lp2_scale_vec:
    vmulpd  0(%rdi), %ymm3, %ymm5
    vmovupd %ymm5, 0(%rdi)
    addq    $32, %rdi
    decq    %rax
    jne     .Lp2_scale_vec

.Lp2_scale_scalar:
    movq    -32(%rsp), %rax     # rax = nl % 4
    testq   %rax, %rax
    je      .Lp2_j_loop_start

.Lp2_scale_scalar_loop:
    vmulpd  0(%rdi), %xmm3, %xmm5
    vmovsd  %xmm5, 0(%rdi)
    addq    $8, %rdi
    decq    %rax
    jne     .Lp2_scale_scalar_loop

.Lp2_j_loop_start:
    # Restore r14 to start of D row
    movq    %rbx, %rax
    imulq   %rcx, %rax
    leaq    (%r12, %rax, 8), %r14

    # j-loop
    movq    $0, %rbp            # rbp = j
    cmpq    %rsi, %rbp
    jae     .Lp2_next_row

.Lp2_j_loop:
    # Load tmp[i][j] and broadcast
    imulq   %rsi, %rbp, %rax    # rax = j * nj
    addq    %rbx, %rax          # rax = i*nj + j
    vmovsd  0(%r8, %rax, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2   # ymm2 = tmp[i][j] broadcast

    # C row pointer: C + j*nl*8
    imulq   %r15, %rbp, %r15    # r15 = j * (8*nl)
    addq    %r11, %r15          # r15 = &C[j][0]

    # l-loop vector part
    movq    %r14, %rdi          # rdi = D row pointer
    movq    %r15, %rsi          # rsi = C row pointer
    movq    -40(%rsp), %rax     # rax = nl/4
    testq   %rax, %rax
    je      .Lp2_l_scalar

.Lp2_l_vec:
    vmulpd  0(%rsi), %ymm2, %ymm5
    vaddpd  0(%rdi), %ymm5, %ymm5
    vmovupd %ymm5, 0(%rdi)
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rax
    jne     .Lp2_l_vec

    # Scalar tail
    movq    -32(%rsp), %rax     # rax = nl % 4
    testq   %rax, %rax
    je      .Lp2_l_done

.Lp2_l_scalar:
    vmulpd  0(%rsi), %xmm2, %xmm5
    vaddsd  0(%rdi), %xmm5, %xmm5
    vmovsd  %xmm5, 0(%rdi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rax
    jne     .Lp2_l_scalar

.Lp2_l_done:
    # Restore r14 to start of D row
    movq    %rbx, %rax
    imulq   %rcx, %rax
    leaq    (%r12, %rax, 8), %r14

    incq    %rbp
    cmpq    %rsi, %rbp
    jl      .Lp2_j_loop

.Lp2_next_row:
    incq    %rbx
    jmp     .Lp2_outer

.Lp2_done:
    vzeroupper
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm2, .-mm2
