    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # Save callee-saved registers if needed (none used)
    # n in rdi, A in rsi, B in rdx, tmp in rcx, x in r8, y in r9
    # alpha in xmm0, beta in xmm1

    # Compute n & -4 (vector count)
    movq %rdi, %rax
    andq $-4, %rax          # rax = n & -4, number of elements for vector loop

    # Broadcasting alpha and beta into ymm6, ymm7 for later use
    vbroadcastsd %xmm0, %ymm6   # ymm6 = alpha replicated
    vbroadcastsd %xmm1, %ymm7   # ymm7 = beta replicated

    # Initialize row index i = 0
    xorl %r10d, %r10d        # r10 = 0

    # Main row loop
.Lrow_loop:
    cmpq %rdi, %r10
    jge .Ldone               # if i >= n, done

    # Clear accumulators ymm2 (for A) and ymm3 (for B)
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    # Vector loop counter j = 0
    xorl %r11d, %r11d        # r11 = 0

    # Check if vector part has work
    testq %rax, %rax
    je .Lscalar_start

.Lvector_loop:
    cmpq %rax, %r11
    jge .Lvector_done

    # Load x[j..j+3]
    vmovupd (%r8,%r11,8), %ymm4   # ymm4 = x[j..j+3]

    # Load A[i][j..j+3] and multiply-add
    vmovupd (%rsi,%r11,8), %ymm5  # ymm5 = A[i][j..j+3]
    vmulpd %ymm4, %ymm5, %ymm5    # ymm5 = A[i][j] * x[j]
    vaddpd %ymm5, %ymm2, %ymm2    # accumulate A

    # Load B[i][j..j+3] and multiply-add
    vmovupd (%rdx,%r11,8), %ymm5  # ymm5 = B[i][j..j+3]
    vmulpd %ymm4, %ymm5, %ymm5    # ymm5 = B[i][j] * x[j]
    vaddpd %ymm5, %ymm3, %ymm3    # accumulate B

    addq $4, %r11
    jmp .Lvector_loop

.Lvector_done:
    # Reduce ymm2 (A-sum) to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm5
    vaddpd %xmm5, %xmm2, %xmm2    # xmm2 = lower + upper 128 of ymm2
    vmovddup %xmm2, %xmm5         # duplicate low lane
    vaddsd %xmm5, %xmm2, %xmm2    # xmm2 = sum of all 4 doubles (low scalar)

    # Reduce ymm3 (B-sum) to scalar in xmm3
    vextractf128 $1, %ymm3, %xmm5
    vaddpd %xmm5, %xmm3, %xmm3
    vmovddup %xmm3, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3

    # Store tmp[i] = A-sum
    vmovsd %xmm2, (%rcx,%r10,8)   # tmp[i] = A_sum

    # Compute y[i] = alpha * A_sum + beta * B_sum
    vmulsd %xmm0, %xmm2, %xmm4    # alpha * A_sum
    vmulsd %xmm1, %xmm3, %xmm5    # beta * B_sum
    vaddsd %xmm5, %xmm4, %xmm4    # alpha*A_sum + beta*B_sum
    vmovsd %xmm4, (%r9,%r10,8)    # y[i] = result

    jmp .Lnext_row

.Lscalar_start:
    # Scalar loop for remaining columns (also handles n < 4)
    xorl %r11d, %r11d            # j = 0
    vxorpd %xmm2, %xmm2, %xmm2   # A_sum = 0.0
    vxorpd %xmm3, %xmm3, %xmm3   # B_sum = 0.0

.Lscalar_loop:
    cmpq %rdi, %r11
    jge .Lscalar_done

    # A[i][j] * x[j]
    movsd (%rsi,%r11,8), %xmm4
    mulsd (%r8,%r11,8), %xmm4
    addsd %xmm4, %xmm2

    # B[i][j] * x[j]
    movsd (%rdx,%r11,8), %xmm4
    mulsd (%r8,%r11,8), %xmm4
    addsd %xmm4, %xmm3

    incq %r11
    jmp .Lscalar_loop

.Lscalar_done:
    # Store tmp and y
    vmovsd %xmm2, (%rcx,%r10,8)   # tmp[i] = A_sum
    vmulsd %xmm0, %xmm2, %xmm4    # alpha * A_sum
    vmulsd %xmm1, %xmm3, %xmm5    # beta * B_sum
    vaddsd %xmm5, %xmm4, %xmm4    # alpha*A_sum + beta*B_sum
    vmovsd %xmm4, (%r9,%r10,8)    # y[i] = result

.Lnext_row:
    # Move pointers to next rows
    lea (%rsi,%rdi,8), %rsi       # A += n * 8
    lea (%rdx,%rdi,8), %rdx       # B += n * 8
    incq %r10
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size gesummv, .-gesummv
