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
    movq %rdi, %rbx            # rbx = n

    # Compute n & -4 for vector portion
    movq %rdi, %rax
    andq $-4, %rax             # rax = largest multiple of 4 <= n

    # r12 will hold pointer to current row of A
    movq %r9, %r12             # r12 = A (start of row 0)

    # r10 = row index i
    xorl %r10d, %r10d

    # r14 = 8 * n (bytes per row)
    movq %rbx, %r14
    shlq $3, %r14              # r14 = 8 * n

.L_row_loop:
    cmpq %rbx, %r10
    jge .L_done

    # At this point:
    #   r12 = pointer to A[i][0]
    #   r10 = i
    #   rbx = n
    #   rax = n & -4
    #   rsi = x1, rdx = x2, rcx = y_1, r8 = y_2
    #   r14 = 8 * n

    # Clear the accumulator for dot product A[i] . y_1
    vzeroupper
    vxorpd %ymm0, %ymm0, %ymm0

    # Broadcast y_2[i] into ymm1
    # Address of y_2[i]: r8 + 8*i
    movq %r10, %r11
    shlq $3, %r11              # r11 = 8*i
    leaq (%r8, %r11), %r11    # r11 = &y_2[i]
    vmovsd (%r11), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # ---- Vector portion: columns 0 to (n&-4)-1, step 4 ----
    # r11 = number of 4-double chunks (rax/4)
    movq %rax, %r11
    sarq $2, %r11              # r11 = number of 4-double chunks

    xorl %r13d, %r13d

.L_vec_loop:
    cmpq %r11, %r13
    jge .L_vec_done

    # Offset in bytes for this chunk: 32 * r13
    leaq (%r13, %r13, 4), %r15
    sarq $1, %r15              # r15 = r13 * 4 (wait, leaq (%r13, %r13, 4) gives r13*5, that's wrong)
    # Let me fix this. I need r15 = r13 * 4, then multiply by 8 for bytes.
    # Actually, leaq (%r13, %r13, 4) computes r13 + r13*4 = 5*r13, which is wrong.
    # I need a different approach.
    
    # Let me use imulq
    movq %r13, %r15
    imulq $32, %r15            # r15 = r13 * 32 (byte offset)

    # Load A[i][j..j+3] from r12 + r15
    vmovupd (%r12, %r15), %ymm2
    # Load y_1[j..j+3] from rcx + r15
    vmovupd (%rcx, %r15), %ymm4
    # Multiply: ymm2 = A[i][j..j+3] * y_1[j..j+3]
    vmulpd %ymm4, %ymm2, %ymm2
    # Add to accumulator
    vaddpd %ymm2, %ymm0, %ymm0

    # Update x2[j..j+3] += A[i][j..j+3] * y_2[i]
    # ymm1 holds y_2[i] broadcast
    # ymm2 currently holds A[i][j..j+3] * y_1[j..j+3], but we need A[i][j..j+3] * y_2[i]
    # We need to reload A[i][j..j+3] or keep it
    # Let's reload since we overwrote ymm2
    vmovupd (%r12, %r15), %ymm5
    vmulpd %ymm1, %ymm5, %ymm5  # ymm5 = A[i][j..j+3] * y_2[i]
    vmovupd (%rdx, %r15), %ymm4
    vaddpd %ymm5, %ymm4, %ymm4  # ymm4 = x2[j..j+3] + A[i][j..j+3] * y_2[i]
    vmovupd %ymm4, (%rdx, %r15)

    incq %r13
    jmp .L_vec_loop

.L_vec_done:
    # ---- Reduce ymm0 to scalar ----
    # ymm0 has 4 doubles: [a, b, c, d]
    # We want a+b+c+d
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    # Now xmm0 has [a+c, b+d]
    vshufpd $1, %xmm0, %xmm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    # Now xmm0 has [a+b+c+d, a+b+c+d]

    # ---- Scalar part for remaining columns ----
    # j from rax to n-1
    movq %rax, %r13            # r13 = start of scalar part (number of vector columns)

.L_scalar_loop:
    cmpq %rbx, %r13
    jge .L_scalar_done

    # A[i][j] is at r12 + 8*j
    leaq (%r13, %r13, 7), %r15
    # Wait, leaq (%r13, %r13, 7) = r13 + r13*7 = 8*r13, that's correct!
    vmovsd (%r12, %r15), %xmm2
    # y_1[j] is at rcx + 8*j
    vmovsd (%rcx, %r15), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3  # xmm3 = A[i][j] * y_1[j]
    vaddsd %xmm3, %xmm0, %xmm0

    # x2[j] += A[i][j] * y_2[i]
    # y_2[i] is in ymm1 (or we can use the same broadcast)
    # Actually, we can just use the value from ymm1, but let's extract it or use the original
    # Let's use vmovsd from the original address
    vmovsd (%r8, %r11), %xmm4   # r11 = 8*i from earlier
    vmulsd %xmm2, %xmm4, %xmm4  # xmm4 = A[i][j] * y_2[i]
    vmovsd (%rdx, %r15), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%rdx, %r15)

    incq %r13
    jmp .L_scalar_loop

.L_scalar_done:
    # x1[i] = x1[i] + sum
    # x1[i] is at rsi + 8*i
    leaq (%r10, %r10, 7), %r15  # r15 = 8*i
    vmovsd (%rsi, %r15), %xmm2
    vaddsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi, %r15)

    # Advance row pointer by 8*n
    addq %r14, %r12
    incq %r10
    jmp .L_row_loop

.L_done:
    vzeroupper
    ret

    .size mvt, .-mvt
