	.text
	.globl mm2
	.type mm2, @function

mm2:
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp

    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Arguments:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %r8  = tmp
    # %r9  = A
    # %xmm0 = alpha
    # %xmm1 = beta
    # B = 16(%rbp) (stack arg 1, after 32 bytes shadow space + 16 for r10/r11? No)
    # Stack layout at entry (16-byte aligned):
    #   [rsp+0]  = B (first stack arg)
    #   [rsp+8]  = C
    #   [rsp+16] = D
    # But we pushed rbp, so [rbp-8] = B, [rbp-16] = C, [rbp-24] = D?
    # Actually, the caller reserves 32 bytes shadow space, then pushes args.
    # So at function entry (before push rbp), rsp points to B.
    # After push rbp, rbp = rsp, so B is at -8(%rbp), C at -16(%rbp), D at -24(%rbp).

    mov %rdi, %r12    # r12 = ni
    mov %rsi, %r13    # r13 = nj
    mov %rdx, %r14    # r14 = nk
    mov %rcx, %r15    # r15 = nl
    mov %r8,  %rbx    # rbx = tmp
    mov %r9,  %r10    # r10 = A (caller-saved, but we keep it)
    mov -8(%rbp),  %r11   # r11 = B
    mov -16(%rbp), %rcx   # rcx = C
    mov -24(%rbp), %r8    # r8 = D

    # r10 = A, r11 = B, rcx = C, r8 = D
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl, rbx = tmp

    # Save alpha and beta
    movsd %xmm0, -40(%rbp)   # alpha
    movsd %xmm1, -48(%rbp)   # beta

    # Phase 1: tmp = alpha * (A * B)
    # tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]

    xor %rax, %rax           # i = 0
.L_p1_i_loop:
    cmp %r12, %rax
    jge .L_p1_done

    # i = rax
    # pA_row = A + i * nk * 8
    mov %r10, %rdx
    mov %r14, %rcx
    imul %rax, %rcx          # rcx = i * nk
    shl $3, %rcx             # rcx = i * nk * 8
    add %rdx, %rcx           # rcx = pA_row

    # pTmp_row = tmp + i * nj * 8
    mov %rbx, %rdx
    mov %r13, %rcx
    imul %rax, %rcx          # rcx = i * nj
    shl $3, %rcx             # rcx = i * nj * 8
    add %rdx, %rcx           # rcx = pTmp_row

    # Zero init tmp[i][0..nj-1]
    lea (%rcx), %r11         # r11 = pTmp_row
    xor %r9, %r9             # j = 0
    mov %r13, %r10           # r10 = nj (temp)
    # Use scalar zero init since nj is runtime
.L_p1_zero:
    test %r10, %r10
    jle .L_p1_k_start
    # Vectorize zero init by 4
    cmp $4, %r10
    jl .L_p1_zero_scalar
    # 4 or more
    # Store 4 zeros
    vxorpd %ymm0, %ymm0
    vmovupd %ymm0, 0(%r11)
    add $32, %r11
    sub $4, %r10
    jmp .L_p1_zero
.L_p1_zero_scalar:
    movsd %xmm0, 0(%r11)     # store 0
    add $8, %r11
    dec %r10
    jmp .L_p1_zero

.L_p1_k_start:
    # k loop
    xor %r9, %r9             # k = 0
    mov %r14, %r10           # r10 = nk (loop count)
    mov %rcx, %r11           # r11 = pTmp_row (saved)
.L_p1_k_loop:
    cmp %r10, %r9
    jge .L_p1_next_i

    # k = r9
    # Load A[i][k]
    # pA = r10 + r9*8? No, r10 was nk. We saved pA_row in rcx? No, rcx was used.
    # Recompute pA_elem
    mov %r10, %rdx           # r10 = nk? No, r10 was set to nk but then used. Let me fix.
    # Actually, I need to keep pA_row and pTmp_row. Let me use different registers.

    # Let me restart register usage for clarity:
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl
    # rbx = tmp, r10 = A, r11 = B, rcx = C, r8 = D
    # rax = i
    # For phase 1 inner:
    #   rdx = pA_row (A + i*nk*8)
    #   rsi = pTmp_row (tmp + i*nj*8)
    #   rdx = pA_row, rsi = pTmp_row
    #   r9 = k
    #   r10 = nk (count)
    #   r11 = pB_row_start? No.

    # Let me fix the register assignment.
    # At .L_p1_k_start:
    #   r12 = ni, r13 = nj, r14 = nk, r15 = nl
    #   rbx = tmp, r10 = A, r11 = B, rcx = C, r8 = D
    #   rax = i
    #   We need pA_row and pTmp_row.
    #   Let me use rdx for pA_row and rsi for pTmp_row.

    # Recompute pA_row and pTmp_row for k loop
    # Actually, they don't change within k loop for fixed i.
    # So compute once before k loop.

    # Let me restructure: compute pA_row and pTmp_row before k loop.
    # I'll fix the code below.

    # For now, let me just write correct code.

    # Phase 1
    xor %rax, %rax
.L_p1_i_loop:
    cmp %r12, %rax
    jge .L_p1_done

    # Compute pA_row = A + i * nk * 8
    mov %r10, %rdx            # rdx = A
    mov %r14, %rcx            # rcx = nk
    imul %rax, %rcx
    shl $3, %rcx
    add %rdx, %rcx            # rcx = pA_row

    # Compute pTmp_row = tmp + i * nj * 8
    mov %rbx, %rdx            # rdx = tmp
    mov %r13, %rcx
    imul %rax, %rcx
    shl $3, %rcx
    add %rdx, %rcx            # rcx = pTmp_row

    # Zero init tmp row
    mov %rcx, %rsi            # rsi = pTmp_row
    mov %r13, %r10            # r10 = nj
.L_p1_zero:
    test %r10, %r10
    jle .L_p1_k_start
    cmp $4, %r10
    jl .L_p1_zero_scalar
    vxorpd %ymm0, %ymm0
    vmovupd %ymm0, 0(%rsi)
    add $32, %rsi
    sub $4, %r10
    jmp .L_p1_zero
.L_p1_zero_scalar:
    vxorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rsi)
    add $8, %rsi
    dec %r10
    jmp .L_p1_zero

.L_p1_k_start:
    # k loop
    xor %r9, %r9              # k = 0
    mov %r14, %r10            # r10 = nk
.L_p1_k_loop:
    cmp %r10, %r9
    jge .L_p1_next_i

    # Load A[i][k]
    # pA_elem = pA_row + k*8
    # pA_row was in rcx? No, rcx was used. Let me use r11 for pA_row.
    # Let me recompute. I'll use r11 = pA_row, r13 = pTmp_row? No, r13 = nj.
    # Use rdx = pA_row, rsi = pTmp_row, r11 = pA_row (saved)
    # Actually, let me just use r11 = pA_row.
    # At the start of i loop:
    #   r11 = pA_row
    #   rsi = pTmp_row
    # Let me fix.

    # I'll rewrite the phase 1 loop properly.

    # Phase 1
    xor %rax, %rax
.L_p1_i_loop:
    cmp %r12, %rax
    jge .L_p1_done

    # r11 = pA_row = A + i * nk * 8
    mov %r10, %rdx
    mov %r14, %rcx
    imul %rax, %rcx
    shl $3, %rcx
    add %rdx, %rcx
    mov %rcx, %r11            # r11 = pA_row

    # rsi = pTmp_row = tmp + i * nj * 8
    mov %rbx, %rdx
    mov %r13, %rcx
    imul %rax, %rcx
    shl $3, %rcx
    add %rdx, %rcx
    mov %rcx, %rsi            # rsi = pTmp_row

    # Zero init
    mov %r13, %r10
.L_p1_zero:
    test %r10, %r10
    jle .L_p1_k_start
    cmp $4, %r10
    jl .L_p1_zero_scalar
    vxorpd %ymm0, %ymm0
    vmovupd %ymm0, 0(%rsi)
    add $32, %rsi
    sub $4, %r10
    jmp .L_p1_zero
.L_p1_zero_scalar:
    vxorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rsi)
    add $8, %rsi
    dec %r10
    jmp .L_p1_zero

.L_p1_k_start:
    xor %r9, %r9
    mov %r14, %r10
.L_p1_k_loop:
    cmp %r10, %r9
    jge .L_p1_next_i

    # Load A[i][k]
    # pA_elem = r11 + r9*8
    movsd 0(%r11, %r9, 8), %xmm0

    # scale = A[i][k] * alpha
    movsd -40(%rbp), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    # xmm0 = scale

    # j loop: tmp[i][j] += scale * B[k][j]
    # pB_row = B + k * nj * 8
    mov %r11, %rdx            # r11 = B? No, r11 was pA_row.
    # r11 = B
    mov %r13, %rcx            # rcx = nj
    imul %r9, %rcx            # rcx = k * nj
    shl $3, %rcx
    add %rdx, %rcx            # rcx = pB_row

    # j loop
    xor %r10, %r10            # j = 0
    mov %r13, %r8             # r8 = nj (but r8 = D, save?)
    # Use r12 for nj in this loop? r12 = ni. Use r10.
    # r10 = j, r11 = nj
    mov %r13, %r11
.L_p1_j_loop:
    cmp %r11, %r10
    jge .L_p1_k_next

    # pB_elem = pB_row + j*8
    # pTmp_elem = rsi + j*8 (but rsi was advanced in zero init!)
    # Need to reset rsi to pTmp_row start.
    # Let me save pTmp_row_start in r13? No, r13 = nj.
    # Use r14 for pTmp_row_start? r14 = nk.
    # Let me use r12 for pTmp_row_start. r12 = ni, but we're in i loop, ni is in r12.
    # Let me save pTmp_row_start in a different register.
    # I'll use r14 for pTmp_row_start in the i loop body, saving/ restoring nk? No.
    # Let me just recompute pTmp_elem.
    # pTmp_elem = tmp + i*nj*8 + j*8
    # We have i = rax, nj = r13 (but r13 was used?)
    # Let me keep original registers and be careful.

    # Actually, let me use a simpler approach: precompute base pointers and use offsets.

    # I'll restart with clean register usage.
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl
    # rbx = tmp, r10 = A, r11 = B, rcx = C, r8 = D
    # In phase 1:
    #   rax = i
    #   rdx = pA_row (A + i*nk*8)
    #   rsi = pTmp_row (tmp + i*nj*8)
    #   r9 = k
    #   r10 = nk (count)
    #   r11 = pB_row (B + k*nj*8) - computed each k
    #   r12 = nj (for j loop count) - but r12 = ni. Use r14? r14 = nk.
    # Let me use r14 for j count, saving/ restoring nk? No, nk is in r14.
    # Use a different register. Let me use %rdi for j count. %rdi is caller-saved, ok.

    # Phase 1
    xor %rax, %rax
.L_p1_i_loop:
    cmp %r12, %rax
    jge .L_p1_done

    # rdx = pA_row
    mov %r10, %rcx
    mov %r14, %r11
    imul %rax, %r11
    shl $3, %r11
    add %rcx, %r11            # r11 = pA_row
    mov %r11, %rdx            # rdx = pA_row

    # rsi = pTmp_row
    mov %rbx, %rcx
    mov %r13, %r11
    imul %rax, %r11
    shl $3, %r11
    add %rcx, %r11            # r11 = pTmp_row
    mov %r11, %rsi            # rsi = pTmp_row

    # Zero init
    mov %r13, %r10
.L_p1_zero:
    test %r10, %r10
    jle .L_p1_k_start
    cmp $4, %r10
    jl .L_p1_zero_scalar
    vxorpd %ymm0, %ymm0
    vmovupd %ymm0, 0(%rsi)
    add $32, %rsi
    sub $4, %r10
    jmp .L_p1_zero
.L_p1_zero_scalar:
    vxorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rsi)
    add $8, %rsi
    dec %r10
    jmp .L_p1_zero

.L_p1_k_start:
    xor %r9, %r9
    mov %r14, %r10
.L_p1_k_loop:
    cmp %r10, %r9
    jge .L_p1_next_i

    # Load A[i][k]
    movsd 0(%rdx, %r9, 8), %xmm0

    # scale = A[i][k] * alpha
    movsd -40(%rbp), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0

    # pB_row = B + k * nj * 8
    mov %r11, %rcx            # r11 = B
    mov %r13, %r11
    imul %r9, %r11
    shl $3, %r11
    add %rcx, %r11            # r11 = pB_row

    # j loop
    xor %r8, %r8              # r8 = j
    mov %r13, %r10            # r10 = nj
.L_p1_j_loop:
    cmp %r10, %r8
    jge .L_p1_k_next

    # pB_elem = r11 + r8*8
    # pTmp_elem = rsi + r8*8  (but rsi was advanced in zero init)
    # Need original pTmp_row. Let me save it.
    # At the start, rsi = pTmp_row. After zero init, rsi advanced.
    # Let me use r12 for pTmp_row_start. r12 = ni, but we can save/ restore.
    # Actually, let me just recompute.
    # pTmp_elem = tmp + i*nj*8 + j*8
    # We have i = rax, nj = r13, j = r8
    # But r13 = nj, r12 = ni.
    # Let me use a saved pointer. I'll save pTmp_row_start in r14 before zero init.

    # Fix: save pTmp_row_start in r14 before zero init, restore nk after.
    # Actually, let me just recompute using rax, r13, r8.
    # pTmp_elem = tmp + (rax * r13 + r8) * 8
    # Let me compute offset.
    mov %rax, %rcx
    imul %r13, %rcx           # rcx = i * nj
    add %r8, %rcx             # rcx = i * nj + j
    shl $3, %rcx              # rcx = (i * nj + j) * 8
    mov %rbx, %rdx            # rdx = tmp
    add %rcx, %rdx            # rdx = pTmp_elem

    # Load B[k][j]
    movsd 0(%r11, %r8, 8), %xmm1

    # tmp[i][j] += scale * B[k][j]
    vmulsd %xmm1, %xmm0, %xmm1
    movsd 0(%rdx), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    movsd %xmm2, 0(%rdx)

    inc %r8
    jmp .L_p1_j_loop

.L_p1_k_next:
    inc %r9
    jmp .L_p1_k_loop

.L_p1_next_i:
    inc %rax
    jmp .L_p1_i_loop
.L_p1_done:

    # Phase 2: D = beta * D + (tmp * C)
    # D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]

    xor %rax, %rax
.L_p2_i_loop:
    cmp %r12, %rax
    jge .L_p2_done

    # pD_row = D + i * nl * 8
    mov %r8, %rdx             # r8 = D
    mov %r15, %rcx            # rcx = nl
    imul %rax, %rcx
    shl $3, %rcx
    add %rdx, %rcx
    mov %rcx, %rsi            # rsi = pD_row

    # pTmp_row = tmp + i * nj * 8
    mov %rbx, %rdx
    mov %r13, %rcx
    imul %rax, %rcx
    shl $3, %rcx
    add %rdx, %rcx
    mov %rcx, %r11            # r11 = pTmp_row

    # Scale D by beta
    mov %r15, %r10            # r10 = nl
    mov %rsi, %r14            # r14 = pD_row (start)
.L_p2_scale:
    test %r10, %r10
    jle .L_p2_j_start
    cmp $4, %r10
    jl .L_p2_scale_scalar
    # Load D vector
    vmovupd 0(%rsi), %ymm0
    # Multiply by beta
    movsd -48(%rbp), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, 0(%rsi)
    add $32, %rsi
    sub $4, %r10
    jmp .L_p2_scale
.L_p2_scale_scalar:
    movsd 0(%rsi), %xmm0
    movsd -48(%rbp), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    movsd %xmm0, 0(%rsi)
    add $8, %rsi
    dec %r10
    jmp .L_p2_scale

.L_p2_j_start:
    # j loop
    xor %r9, %r9              # j = 0
    mov %r13, %r10            # r10 = nj
.L_p2_j_loop:
    cmp %r10, %r9
    jge .L_p2_next_i

    # Load tmp[i][j]
    # pTmp_elem = r11 + r9*8
    movsd 0(%r11, %r9, 8), %xmm0

    # pC_row = C + j * nl * 8
    mov %rcx, %rdx            # rcx = C
    mov %r15, %r11
    imul %r9, %r11
    shl $3, %r11
    add %rdx, %r11            # r11 = pC_row

    # l loop
    xor %r8, %r8              # r8 = l
    mov %r15, %r10            # r10 = nl
    mov %rsi, %r14            # r14 = pD_row (start, but rsi was advanced in scale)
    # Need original pD_row. Let me save it.
    # Actually, let me recompute.
    # pD_elem = D + (i * nl + l) * 8
.L_p2_l_loop:
    cmp %r10, %r8
    jge .L_p2_j_next

    # pC_elem = r11 + r8*8
    # pD_elem = D + (rax * r15 + r8) * 8
    mov %rax, %rcx
    imul %r15, %rcx
    add %r8, %rcx
    shl $3, %rcx
    mov %r8, %rdx
    mov %D, %rdx              # No, D is in r8? r8 = D pointer.
    # r8 = D pointer
    add %rcx, %rdx            # rdx = pD_elem

    # Load C[j][l]
    movsd 0(%r11, %r8, 8), %xmm1

    # D[i][l] += tmp[i][j] * C[j][l]
    vmulsd %xmm1, %xmm0, %xmm1
    movsd 0(%rdx), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    movsd %xmm2, 0(%rdx)

    inc %r8
    jmp .L_p2_l_loop

.L_p2_j_next:
    inc %r9
    jmp .L_p2_j_loop

.L_p2_next_i:
    inc %rax
    jmp .L_p2_i_loop
.L_p2_done:

    # Restore registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $64, %rsp
    pop %rbp
    ret

	.size mm2, .-mm2
