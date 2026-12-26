    .text
    .globl trmv
    .type trmv, @function

trmv:
    # rdi = n
    # rsi = L (base pointer)
    # rdx = x
    # rcx = y

    xorl %r8, %r8          # i = 0

    .Lrow_loop:
    cmpq %r8, %rdi
    jge .Ldone

    # r10 = i + 1
    leaq 1(%r8), %r10

    # r11 = r10 & -4 (largest multiple of 4 <= i+1)
    movq %r10, %r11
    andq $-4, %r11

    # Initialize ymm0 to zero
    vpxorq %ymm0, %ymm0, %ymm0

    # Vector part: j = 0, 4, 8, ..., r11-4
    xorl %r9, %r9          # j = 0

    .Lvec_loop:
    cmpq %r9, %r11
    jge .Lvec_done

    # Load L[i][j..j+3] from rsi + 8*j
    leaq (%rsi,%r9,8), %rax
    vmovupd (%rax), %ymm1

    # Load x[j..j+3] from rdx + 8*j
    leaq (%rdx,%r9,8), %rax
    vmulpd (%rax), %ymm1, %ymm2

    # Accumulate
    vaddpd %ymm2, %ymm0, %ymm0

    addq $4, %r9
    jmp .Lvec_loop

    .Lvec_done:
    # Reduce ymm0 = [a, b, c, d] to scalar sum
    # ymm2 = [c, d, c, d] (via vextractf128 $1)
    vextractf128 $1, %ymm0, %ymm2
    # ymm0 = [a+c, b+d, ...]
    vaddpd %ymm2, %ymm0, %ymm0
    # Now ymm0 low 128 = [a+c, b+d]
    # Extract the two doubles and add
    vmovlpd %ymm0, %xmm0            # xmm0 = a+c
    vextractf64x1 $1, %ymm0, %xmm1  # xmm1 = b+d
    vaddpd %xmm1, %xmm0, %xmm0
    # xmm0 now = a+b+c+d

    # Scalar part: j from r11 to i (inclusive)
    # r11 is the number of vector-processed elements (multiple of 4)
    # We need j = r11, r11+1, ..., i
    # Note: i = r10 - 1
    movq %r11, %r9                  # j starts at r11

    .Lscalar_loop:
    cmpq %r9, %r10
    jge .Lscalar_done               # j < i+1 = r10, i.e., j <= i

    # Load L[i][j] from rsi + 8*j
    leaq (%rsi,%r9,8), %rax
    vmovsd (%rax), %xmm1

    # Load x[j] from rdx + 8*j
    leaq (%rdx,%r9,8), %rax
    vmulpd (%rax), %xmm1, %xmm1

    # Add to xmm0
    vaddpd %xmm1, %xmm0, %xmm0

    incq %r9
    jmp .Lscalar_loop

    .Lscalar_done:
    # Store y[i] = xmm0 to rcx + 8*i
    movq %r8, %rax
    vmovsd %xmm0, (%rcx,%rax,8)

    # Advance row pointer: rsi += 8*n
    leaq (%rsi,%rdi,8), %rsi

    # Next row
    incq %r8
    jmp .Lrow_loop

    .Ldone:
    vzeroupper
    ret

    .size trmv, .-trmv
