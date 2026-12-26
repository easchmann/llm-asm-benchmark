    .text
    .globl trmv
    .type trmv, @function

trmv:
    # rdi = n
    # rsi = L (base pointer)
    # rdx = x
    # rcx = y

    xorl %r8d, %r8d          # i = 0
    leaq (%rsi,%rdi,8), %r14 # r14 = 8*n (row stride)

    .Lrow_loop:
    cmpq %r8, %rdi
    jge .Ldone

    # r10 = i + 1 (number of valid entries in this row)
    leaq 1(%r8), %r10

    # r11 = r10 & -4 (largest multiple of 4 <= i+1)
    movq %r10, %r11
    andq $-4, %r11

    # Initialize ymm0 to zero
    vpxorq %ymm0, %ymm0, %ymm0

    # Vector part: j = 0, 4, 8, ..., r11-4
    # We process 4 doubles at a time while j + 4 <= r11
    # i.e., while j < r11
    xorl %r9d, %r9d          # j = 0

    .Lvec_loop:
    cmpq %r9, %r11
    jge .Lvec_done

    # Load L[i][j..j+3] from rsi + 8*j
    vmovupd (%rsi,%r9,8), %ymm1

    # Load x[j..j+3] from rdx + 8*j and multiply
    vmulpd (%rdx,%r9,8), %ymm1, %ymm2

    # Accumulate
    vaddpd %ymm2, %ymm0, %ymm0

    addq $4, %r9
    jmp .Lvec_loop

    .Lvec_done:
    # Reduce ymm0 = [a, b, c, d] to scalar sum
    # ymm0: lanes 0-1 in low 128 (xmm0), lanes 2-3 in high 128
    # Add high 128 to low 128
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    # Now xmm0 = [a+c, b+d]
    # Add the two elements
    movhlps %xmm0, %xmm1
    # xmm1 low 64 bits = b+d
    addsd %xmm1, %xmm0
    # xmm0 = (a+c) + (b+d)

    # Scalar part: j from r11 to i (inclusive)
    # j ranges from r11 to i, where r11 = (i+1) & -4
    # Number of scalar elements: i + 1 - r11
    movq %r11, %r9           # j starts at r11

    .Lscalar_loop:
    cmpq %r9, %r10
    jge .Lscalar_done        # j < r10 = i+1, i.e., j <= i

    # Load L[i][j] from rsi + 8*j
    vmovsd (%rsi,%r9,8), %xmm1

    # Load x[j] from rdx + 8*j and multiply
    vmulpd (%rdx,%r9,8), %xmm1, %xmm1

    # Add to xmm0
    vaddpd %xmm1, %xmm0, %xmm0

    incq %r9
    jmp .Lscalar_loop

    .Lscalar_done:
    # Store y[i] = xmm0 to rcx + 8*i
    vmovsd %xmm0, (%rcx,%r8,8)

    # Advance row pointer: rsi += 8*n
    addq %r14, %rsi

    # Next row
    incq %r8
    jmp .Lrow_loop

    .Ldone:
    vzeroupper
    ret

    .size trmv, .-trmv
