.globl trmv
.text

trmv:
    # Check for n == 0 (though spec says n >= 1, defensive)
    testq %rdi, %rdi
    jle .Ldone

    xorl %r8d, %r8d          # i = 0
    movq %rsi, %r10          # row_ptr = L (current row start)

.Lrow_loop:
    # r10 = current row pointer
    # r8 = i
    leaq 1(%r8), %r9         # r9 = i+1
    movq %r9, %r11
    andq $-4, %r11           # r11 = (i+1) & -4  (number of columns for vector loop)

    vxorpd %ymm0, %ymm0, %ymm0   # accumulator = 0

    # Vector loop: j = 0, step 4, while j < r11
    xorl %r9d, %r9d          # j = 0
    testq %r11, %r11
    je .Lscalar_start        # if no vector work, go scalar

.Lvector_loop:
    # Load L[i][j..j+3]
    vmovupd (%r10,%r9,8), %ymm1
    # Load x[j..j+3]
    vmovupd (%rdx,%r9,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %r9
    cmpq %r11, %r9
    jl .Lvector_loop

.Lscalar_start:
    # Reduce ymm0 to scalar sum
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    vmovsd %xmm0, %xmm0, %xmm0  # redundant, just to have scalar in xmm0[0]

    # Scalar loop: j from r11 while j <= i
    movq %r11, %r9
.Lscalar_loop:
    cmpq %r8, %r9
    jg .Lscalar_done          # if j > i, exit

    movsd (%r10,%r9,8), %xmm1
    mulsd (%rdx,%r9,8), %xmm1
    addsd %xmm1, %xmm0

    incq %r9
    jmp .Lscalar_loop

.Lscalar_done:
    # store y[i] = sum
    movsd %xmm0, (%rcx,%r8,8)

    # Advance row_ptr by n*8
    leaq (%rsi,%rdi,8), %rsi  # L = L + n*8
    movq %rsi, %r10

    incq %r8
    cmpq %rdi, %r8
    jl .Lrow_loop

.Ldone:
    vzeroupper
    ret
