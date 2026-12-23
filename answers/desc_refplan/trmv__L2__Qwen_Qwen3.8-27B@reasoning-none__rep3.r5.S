    .text
    .globl trmv
    .type trmv, @function

trmv:
    # rdi = n
    # rsi = L (base pointer)
    # rdx = x
    # rcx = y

    # Save callee-saved registers we use
    pushq %r12
    pushq %r13
    pushq %r14

    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = L base pointer
    leaq (%r13,%r12,8), %r14  # r14 = 8*n (row stride)

    xorl %r8d, %r8d        # i = 0

    .Lrow_loop:
    cmpq %r8, %r12
    jge .Ldone

    # r10 = i + 1 (number of valid entries in this row)
    leaq 1(%r8), %r10

    # r11 = r10 & -4 (largest multiple of 4 <= i+1)
    movq %r10, %r11
    andq $-4, %r11

    # Initialize ymm0 to zero
    vpxorq %ymm0, %ymm0, %ymm0

    # Vector part: j = 0, 4, 8, ..., r11-4
    # We process 4 doubles at a time while j < r11
    xorl %r9d, %r9d        # j = 0

    .Lvec_loop:
    cmpq %r9, %r11
    jge .Lvec_done

    # Load L[i][j..j+3] from r13 + 8*i*n + 8*j
    # r13 points to L + i*n*8 (advanced by row stride each iteration)
    # So current row base is in r13
    vmovupd (%r13,%r9,8), %ymm1

    # Load x[j..j+3] from rdx + 8*j and multiply
    vmulpd (%rdx,%r9,8), %ymm1, %ymm2

    # Accumulate
    vaddpd %ymm2, %ymm0, %ymm0

    addq $4, %r9
    jmp .Lvec_loop

    .Lvec_done:
    # Reduce ymm0 = [a, b, c, d] to scalar sum
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    # Now xmm0 = [a+c, b+d]
    movhlps %xmm0, %xmm1
    # xmm1 low 64 bits = b+d
    addsd %xmm1, %xmm0
    # xmm0 = (a+c) + (b+d)

    # Scalar part: j from r11 to i (inclusive)
    movq %r11, %r9         # j starts at r11

    .Lscalar_loop:
    cmpq %r9, %r10
    jge .Lscalar_done      # j < r10 = i+1, i.e., j <= i

    # Load L[i][j] from r13 + 8*j
    vmovsd (%r13,%r9,8), %xmm1

    # Load x[j] from rdx + 8*j and multiply
    vmulpd (%rdx,%r9,8), %xmm1, %xmm1

    # Add to xmm0
    vaddpd %xmm1, %xmm0, %xmm0

    incq %r9
    jmp .Lscalar_loop

    .Lscalar_done:
    # Store y[i] = xmm0 to rcx + 8*i
    vmovsd %xmm0, (%rcx,%r8,8)

    # Advance row pointer: r13 += 8*n
    addq %r14, %r13

    # Next row
    incq %r8
    jmp .Lrow_loop

    .Ldone:
    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    ret

    .size trmv, .-trmv
