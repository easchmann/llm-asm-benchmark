    .globl mvt
    .type mvt, @function

mvt:
    # System V calling convention:
    # rdi = n
    # rsi = x1 (double *)
    # rdx = x2 (double *)
    # rcx = y_1 (const double *)
    # r8  = y_2 (const double *)
    # r9  = A (const double *)

    # Save n for later use
    mov rbx, rdi            # rbx = n

    # Compute n & -4 for vector portion
    mov rax, rdi
    and rax, -4             # rax = largest multiple of 4 <= n

    # r12 will hold pointer to current row of A
    mov r12, r9             # r12 = A (start of row 0)

    # r10 = row index i
    xor r10d, r10d

.L_row_loop:
    cmp r10, rbx
    jge .L_done

    # At this point:
    #   r12 = pointer to A[i][0]
    #   r10 = i
    #   rbx = n
    #   rax = n & -4
    #   rsi = x1, rdx = x2, rcx = y_1, r8 = y_2

    # Clear the accumulator for dot product A[i] . y_1
    vzeroaps ymm0

    # Broadcast y_2[i] into ymm1
    # Address of y_2[i]: r8 + 8*i
    mov rax, r10
    imul rax, rbx           # Not needed; we just need 8*i
    mov r11, r10
    shl r11, 3              # r11 = 8*i
    add r11, r8             # r11 = &y_2[i]
    vmovsd xmm1, [r11]
    vbroadcastsd ymm1, xmm1

    # ---- Vector portion: columns 0 to (n&-4)-1, step 4 ----
    mov r11, rax            # Number of doubles in vector portion
    shr r11, 2              # r11 = number of 4-double chunks

    xor r12d, r12d          # Use r12d as chunk index... but r12 is row ptr.
    # Let's use r13 as the chunk index.
    xor r13d, r13d

.L_vec_loop:
    cmp r13, r11
    jge .L_vec_done

    # Offset in bytes for this chunk: 8 * 4 * r13 = 32 * r13
    mov r14, r13
    imul r14, r14, 32       # r14 = byte offset within row

    # Load A[i][j..j+3] from r12 + r14
    vmovupd ymm2, [r12 + r14]

    # Load y_1[j..j+3] from rcx + r14
    vmovupd ymm3, [rcx + r14]

    # ymm0 += ymm2 * ymm3  (dot product accumulation)
    vmulpd ymm2, ymm2, ymm3
    vaddpd ymm0, ymm0, ymm2

    # x2[j..j+3] += A[i][j..j+3] * y_2[i]
    # ymm1 = broadcast y_2[i]
    # Load x2 chunk
    vmovupd ymm4, [rdx + r14]
    # A_row * y_2[i]
    vmulpd ymm2, [r12 + r14], ymm1
    # Wait, we already loaded A_row into ymm2 above. But we overwrote it.
    # Let me reload or restructure.
    # Better: reload A_row for the x2 update.
    vmovupd ymm2, [r12 + r14]
    vmulpd ymm2, ymm2, ymm1
    vaddpd ymm4, ymm4, ymm2
    vmovupd [rdx + r14], ymm4

    add r13d, 1
    jmp .L_vec_loop

.L_vec_done:
    # ---- Reduce ymm0 to scalar ----
    # ymm0 = [a, b, c, d]
    # We want a+b+c+d
    # Use shuffle + add approach
    vshufpd ymm1, ymm0, 0x1    # [b, a, d, c]
    vaddpd ymm0, ymm0, ymm1   # [a+b, a+b, c+d, c+d]
    # Now extract high 128 and add to low 128
    vextractf128 xmm1, ymm0, 1  # xmm1 = [c+d, c+d]
    # Low 128 of ymm0 is [a+b, a+b]. Get it via extract.
    vextractf128 xmm2, ymm0, 0  # xmm2 = [a+b, a+b]
    vaddpd xmm1, xmm1, xmm2     # xmm1 = [total, total]
    # The scalar sum is in the low double of xmm1.

    # ---- Scalar tail: columns (n&-4) to n-1 ----
    mov r11, rax            # Start column = n & -4
    mov r13, rbx            # End column = n

.L_scalar_loop:
    cmp r11, r13
    jge .L_scalar_done

    # Offset in bytes: 8 * r11
    mov r14, r11
    shl r14, 3

    # Load A[i][j]
    vmovsd xmm3, [r12 + r14]

    # y_1[j]
    vmovsd xmm4, [rcx + r14]
    vmulsd xmm3, xmm3, xmm4
    # Add to dot product (xmm1 low double)
    vaddsd xmm1, xmm1, xmm3

    # x2[j] += A[i][j] * y_2[i]
    # Need y_2[i] as scalar. We have it in ymm1? No, ymm1 was overwritten.
    # Reload y_2[i]: address r8 + 8*i
    mov r15, r10
    shl r15, 3
    add r15, r8
    vmovsd xmm4, [r15]
    # A[i][j] * y_2[i]
    vmulsd xmm3, [r12 + r14], xmm4
    # x2[j] += that
    vmovsd xmm4, [rdx + r14]
    vaddsd xmm4, xmm4, xmm3
    vmovsd [rdx + r14], xmm4

    add r11, 1
    jmp .L_scalar_loop

.L_scalar_done:
    # x1[i] += dot product (xmm1 low double)
    mov r14, r10
    shl r14, 3
    add r14, rsi
    vmovsd xmm3, [r14]
    vaddsd xmm3, xmm3, xmm1
    vmovsd [r14], xmm3

    # Advance to next row
    add r10, 1
    # r12 += 8 * n
    mov r14, rbx
    shl r14, 3
    add r12, r14

    jmp .L_row_loop

.L_done:
    vzeroupper
    ret

    .size mvt, .-mvt
