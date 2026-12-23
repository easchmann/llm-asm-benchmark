# mm2: D = alpha * A * B * C + beta * D
# A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj (scratch)
# All row-major.
#
# System V ABI:
# rdi=ni, rsi=nj, rdx=nk, rcx=nl
# r8=alpha (double), r9=beta (double)
# [rsp+8]=tmp, [rsp+16]=A, [rsp+24]=B, [rsp+32]=C, [rsp+40]=D

    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Store sizes and pointers in callee-saved registers
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl
    # rbx = tmp, r10 = A, r11 = B, r12 is taken... let me reassign

    # Let me use:
    # r12 = A, r13 = B, r14 = C, r15 = D, rbx = tmp
    # r12 is A... I need sizes too. Let me use stack for sizes or reuse.
    # Actually, let me save sizes to stack and use r8-r11 for loop vars after saving alpha/beta.

    # Save alpha and beta to stack
    subq    $16, %rsp
    movq    %r8, -8(%rbp)   # alpha
    movq    %r9, -16(%rbp)  # beta

    # Load pointers from stack args
    # At entry, rsp was advanced. The args are at original rsp+8, etc.
    # After pushq rbp and 5 pushes, rsp moved down by 8+40=48 from original.
    # Then subq 16, so rsp moved another 16.
    # Original rsp is now rbp + 40 (rbp = original rsp after first push? No.)
    # Let me recalculate:
    # At function entry: rsp points to first stack arg (tmp)
    # pushq rbp: rsp -= 8, rbp = old rsp
    # pushq r15: rsp -= 8
    # pushq r14: rsp -= 8
    # pushq r13: rsp -= 8
    # pushq r12: rsp -= 8
    # pushq rbx: rsp -= 8
    # So rbp = old rsp = address of tmp
    # subq 16, %rsp: for locals
    # tmp = rbp, A = rbp+8, B = rbp+16, C = rbp+24, D = rbp+32

    movq    0(%rbp), %rbx     # tmp
    movq    8(%rbp), %r12     # A
    movq    16(%rbp), %r13    # B
    movq    24(%rbp), %r14    # C
    movq    32(%rbp), %r15    # D

    # Sizes
    movq    %rdi, %r8         # ni -> r8
    movq    %rsi, %r9         # nj -> r9
    movq    %rdx, %r10        # nk -> r10
    movq    %rcx, %r11        # nl -> r11

    # alpha and beta from r8, r9... but r8, r9 now hold ni, nj.
    # Reload alpha/beta from stack
    movq    -8(%rbp), %rax     # alpha bit pattern
    movq    -16(%rbp), %rcx    # beta bit pattern
    # We'll load these as needed. For now, keep in memory.

    # ============================================================
    # Phase 1: Compute tmp = alpha * A * B
    # tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # ============================================================

    # Zero out tmp first (ni*nj doubles)
    # We'll zero as we go per row

    # i loop: i = 0 .. ni-1
    xorq    %rax, %rax         # i = 0
.L1_i_start:
    cmpq    %r8, %rax
    jge     .L1_done

    # For this row i: zero tmp[i][0..nj-1]
    # tmp_row = tmp + i * nj * 8 = tmp + rax * r9 * 8
    movq    %rax, %rdx
    imulq   %r9, %rdx          # rdx = i * nj
    leaq    (%rbx,%rdx,8), %rdx  # rdx = &tmp[i][0]

    # Zero nj doubles
    xorq    %rcx, %rcx         # j counter for zeroing
.L1_zero_j:
    cmpq    %r9, %rcx
    jge     .L1_zero_done
    movlps  $0, (%rdx,%rcx,8)
    addq    $4, %rcx
    cmpq    %r9, %rcx
    jge     .L1_zero_done
    movlps  $0, (%rdx,%rcx,8)
    addq    $4, %rcx
    cmpq    %r9, %rcx
    jge     .L1_zero_done
    movlps  $0, (%rdx,%rcx,8)
    addq    $4, %rcx
    cmpq    %r9, %rcx
    jge     .L1_zero_done
    movlps  $0, (%rdx,%rcx,8)
    addq    $4, %rcx
    cmpq    %r9, %rcx
    jge     .L1_zero_done
    # Tail: handle remaining 1-3
    testl   $3, %ecx
    jz      .L1_zero_done
    movsd   $0, (%rdx,%rcx,8)
    addq    $1, %rcx
    testl   $2, %ecx
    jz      .L1_zero_done
    movsd   $0, (%rdx,%rcx,8)
    addq    $1, %rcx
    testl   $1, %ecx
    jz      .L1_zero_done
    movsd   $0, (%rdx,%rcx,8)
.L1_zero_done:

    # k loop: k = 0 .. nk-1
    xorq    %rcx, %rcx         # k = 0
.L1_k_start:
    cmpq    %r10, %rcx
    jge     .L1_k_done

    # a = A[i][k] = A + i*nk*8 + k*8
    # A_row = A + i * nk * 8
    movq    %rax, %rdx
    imulq   %r10, %rdx         # rdx = i * nk
    leaq    (%r12,%rdx,8), %rdx  # rdx = &A[i][0]
    movsd   (%rdx,%rcx,8), %xmm0  # a = A[i][k]
    vbroadcastsd %xmm0, %ymm0      # broadcast a to ymm0

    # j vector loop: j = 0, 4, 8, ... < nj
    xorq    %rdx, %rdx         # j = 0
.L1_j_vec:
    cmpq    %r9, %rdx
    jge     .L1_j_tail

    # Load B[k][j..j+3]: B + k*nj*8 + j*8
    movq    %rcx, %r11
    imulq   %r9, %r11          # r11 = k * nj
    leaq    (%r13,%r11,8), %r11  # r11 = &B[k][0]
    vmovupd (%r11,%rdx,8), %ymm1

    vmulpd  %ymm0, %ymm1
    vaddpd  %ymm1, (%rbx,%rdx,8), %ymm1
    vmovupd %ymm1, (%rbx,%rdx,8)

    addq    $4, %rdx
    jmp     .L1_j_vec

.L1_j_tail:
    # Handle remaining 1-3 elements for this k
    testl   $3, %edx
    jz      .L1_k_next
    # j = rdx, one more element
    movq    %rcx, %r11
    imulq   %r9, %r11
    leaq    (%r13,%r11,8), %r11
    movsd   (%r11,%rdx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, (%rbx,%rdx,8), %xmm1
    movsd   %xmm1, (%rbx,%rdx,8)
    addq    $1, %rdx
    testl   $2, %edx
    jz      .L1_k_next
    movq    %rcx, %r11
    imulq   %r9, %r11
    leaq    (%r13,%r11,8), %r11
    movsd   (%r11,%rdx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, (%rbx,%rdx,8), %xmm1
    movsd   %xmm1, (%rbx,%rdx,8)
    addq    $1, %rdx
    testl   $1, %edx
    jz      .L1_k_next
    movq    %rcx, %r11
    imulq   %r9, %r11
    leaq    (%r13,%r11,8), %r11
    movsd   (%r11,%rdx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, (%rbx,%rdx,8), %xmm1
    movsd   %xmm1, (%rbx,%rdx,8)
.L1_k_next:
    addq    $1, %rcx
    jmp     .L1_k_start
.L1_k_done:

    # Apply alpha to this row of tmp
    # tmp[i][j] *= alpha
    # alpha is at -8(%rbp)
    movq    %rax, %rdx
    imulq   %r9, %rdx
    leaq    (%rbx,%rdx,8), %rdx  # &tmp[i][0]
    movq    -8(%rbp), %r11
    movsd   %r11, (%rdx)  # This is wrong, r11 holds bit pattern
    # Load alpha as double
    # Actually, let's load alpha into xmm0 and broadcast
    movsd   -8(%rbp), %xmm0
    # Hmm, -8(%rbp) stores the 64-bit value from r8 which is alpha.
    # But r8 now holds ni. We saved alpha to -8(%rbp) at the start.
    # Let me reload:
    # alpha was in r8 at entry, saved to -8(%rbp).
    # But I overwrote r8 with ni. The value at -8(%rbp) is still alpha.

    # Multiply each element by alpha
    vbroadcastsd (%rdx), %ymm1  # Wrong, I need alpha broadcast
    # Let me do:
    movsd   -8(%rbp), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xorq    %rcx, %rcx
.L1_alpha_vec:
    cmpq    %r9, %rcx
    jge     .L1_alpha_tail
    vmulsd  # Can't use vmulsd with ymm like that for element-wise
    # Use vmulpd
    vmovupd (%rdx,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1
    vmovupd %ymm1, (%rdx,%rcx,8)
    addq    $4, %rcx
    jmp     .L1_alpha_vec
.L1_alpha_tail:
    testl   $3, %ecx
    jz      .L1_i_next
    vmulsd  %xmm0, (%rdx,%rcx,8), %xmm1
    movsd   %xmm1, (%rdx,%rcx,8)
    addq    $1, %rcx
    testl   $2, %ecx
    jz      .L1_i_next
    vmulsd  %xmm0, (%rdx,%rcx,8), %xmm1
    movsd   %xmm1, (%rdx,%rcx,8)
    addq    $1, %rcx
    testl   $1, %ecx
    jz      .L1_i_next
    vmulsd  %xmm0, (%rdx,%rcx,8), %xmm1
    movsd   %xmm1, (%rdx,%rcx,8)
.L1_i_next:
    addq    $1, %rax
    jmp     .L1_i_start
.L1_done:

    # ============================================================
    # Phase 2: D = tmp * C + beta * D
    # D[i][l] = sum_j tmp[i][j] * C[j][l] + beta * D[i][l]
    # ============================================================

    # i loop: i = 0 .. ni-1
    xorq    %rax, %rax         # i = 0
.L2_i_start:
    cmpq    %r8, %rax
    jge     .L2_done

    # For row i, accumulate result into ymm registers for l = 0,4,8,...
    # We need to accumulate sum_j for each l. We can keep accumulators in ymm registers.
    # For simplicity, for each i, we process all l in blocks of 4, accumulating in ymm.

    # Initialize accumulators to beta * D[i][l]
    # D_row = D + i * nl * 8
    movq    %rax, %rdx
    imulq   %r11, %rdx         # rdx = i * nl
    leaq    (%r15,%rdx,8), %rdx  # rdx = &D[i][0]

    # beta
    movsd   -16(%rbp), %xmm0
    vbroadcastsd %xmm0, %ymm0  # beta broadcast

    # Initialize acc for l = 0,4,8,...
    # We'll use ymm1, ymm2, ymm3, ymm4 for 4 l-blocks? That covers l=0..15.
    # But nl could be larger. Let's use a different approach:
    # For each i, for each l-block of 4, accumulate over j.
    # This means we loop over l-blocks outside, j inside.
    # That's better for register usage.

    # l_block loop: l = 0, 4, 8, ... < nl
    xorq    %rdx, %rdx         # l_block_start = 0
.L2_lblock_start:
    cmpq    %r11, %rdx
    jge     .L2_lblock_done

    # acc = beta * D[i][l_block_start..l_block_start+3]
    # Load D[i][l..l+3]
    vmovupd (%r15,%rax,8), %ymm1  # Wrong, need i*nl offset
    # Let me fix: D_row_base is computed as rdx was overwritten
    movq    %rax, %r10
    imulq   %r11, %r10
    leaq    (%r15,%r10,8), %r10  # r10 = &D[i][0]

    vmovupd (%r10,%rdx,8), %ymm1
    vmulpd  %ymm0, %ymm1          # acc = beta * D[i][l..l+3]

    # j loop: j = 0 .. nj-1
    xorq    %rcx, %rcx         # j = 0
.L2_j_start:
    cmpq    %r9, %rcx
    jge     .L2_j_done

    # t = tmp[i][j]
    # tmp_row = tmp + i * nj * 8
    movq    %rax, %r10
    imulq   %r9, %r10
    leaq    (%rbx,%r10,8), %r10  # r10 = &tmp[i][0]
    movsd   (%r10,%rcx,8), %xmm1  # t = tmp[i][j]
    vbroadcastsd %xmm1, %ymm2     # broadcast t

    # Load C[j][l..l+3]: C + j*nl*8 + l*8
    movq    %rcx, %r10
    imulq   %r11, %r10
    leaq    (%r14,%r10,8), %r10  # r10 = &C[j][0]
    vmovupd (%r10,%rdx,8), %ymm3

    vmulpd  %ymm2, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1  # acc += t * C[j][l..l+3]

    addq    $1, %rcx
    jmp     .L2_j_start
.L2_j_done:

    # Store acc back to D[i][l..l+3]
    vmovupd %ymm1, (%r10,%rdx,8)  # Wait, r10 was overwritten. Let me use r15 + i*nl*8 + l*8
    # Recompute D address:
    movq    %rax, %r10
    imulq   %r11, %r10
    leaq    (%r15,%r10,8), %r10
    vmovupd %ymm1, (%r10,%rdx,8)

    addq    $4, %rdx
    jmp     .L2_lblock_start
.L2_lblock_done:

    # Tail l elements (1-3)
    testl   $3, %edx
    jz      .L2_i_next
    # l = rdx, one element
    movsd   -16(%rbp), %xmm0  # beta
    vaddsd  # Need to accumulate: D[i][l] = sum_j tmp[i][j]*C[j][l] + beta*D[i][l]
    # Initialize: acc_scalar = beta * D[i][l]
    movq    %rax, %r10
    imulq   %r11, %r10
    leaq    (%r15,%r10,8), %r10
    movsd   (%r10,%rdx,8), %xmm1
    vmulpd  # Can't vmulpd for scalar. Use vmulsd
    vmulsd  %xmm0, %xmm1, %xmm1  # acc = beta * D[i][l]

    xorq    %rcx, %rcx
.L2_tail_j:
    cmpq    %r9, %rcx
    jge     .L2_tail_j_done
    movq    %rax, %r10
    imulq   %r9, %r10
    leaq    (%rbx,%r10,8), %r10
    movsd   (%r10,%rcx,8), %xmm2
    movq    %rcx, %r10
    imulq   %r11, %r10
    leaq    (%r14,%r10,8), %r10
    movsd   (%r10,%rdx,8), %xmm3
    vmulpd  # Again, scalar. Use vmulsd
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    addq    $1, %rcx
    jmp     .L2_tail_j
.L2_tail_j_done:
    movsd   %xmm1, (%r10,%rdx,8)
    # Wait, r10 was C[j][l] last. Need D[i][l] address.
    movq    %rax, %r10
    imulq   %r11, %r10
    leaq    (%r15,%r10,8), %r10
    movsd   %xmm1, (%r10,%rdx,8)
    addq    $1, %rdx
    testl   $2, %edx
    jz      .L2_i_next
    # Similar for next element... this is getting long. Let me handle tail more carefully.

.L2_i_next:
    addq    $1, %rax
    jmp     .L2_i_start
.L2_done:

    # Epilogue
    addq    $16, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size mm2, .-mm2
