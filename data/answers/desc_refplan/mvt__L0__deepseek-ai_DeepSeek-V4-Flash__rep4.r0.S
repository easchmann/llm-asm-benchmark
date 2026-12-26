.globl mvt
mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    # Preserve no callee-saved registers  (we use only caller-saved)

    testq %rdi, %rdi
    jle   .L_done

    movq  %rdi, %r10        # r10 = i (row index)
    xorl  %r10d, %r10d      # i = 0

    movq  %rdi, %rax
    andq  $-4, %rax         # rax = n & ~3  (number of vector columns)

    # Need to separately handle n < 4 -> scalar-only
    cmpq  $4, %rdi
    jl    .L_scalar_only

.L_row_loop:
    # For row i: r9 points to A + i*n*8 (row pointer)
    vxorpd %ymm2, %ymm2, %ymm2      # ymm2 = 0 (dot product accumulator)
    vbroadcastsd (%r8,%r10,8), %ymm3 # ymm3 = y_2[i] repeated 4 times

    xorl  %r11d, %r11d              # j = 0

.L_vec_col_loop:
    cmpq  %rax, %r11
    jge   .L_vec_done

    # Load A[row + j] ... A[row + j+3]
    vmovupd (%r9,%r11,8), %ymm4
    # Load y_1[j] .. y_1[j+3]
    vmovupd (%rcx,%r11,8), %ymm5

    # ymm2 += A * y_1[j..j+3]
    vmulpd %ymm5, %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # x2[j..j+3] += A * y_2[i]
    vmulpd %ymm3, %ymm4, %ymm4
    # Load x2[j..j+3]
    vmovupd (%rdx,%r11,8), %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r11,8)

    addq  $4, %r11
    jmp   .L_vec_col_loop

.L_vec_done:
    # Reduce ymm2 to scalar: sum of 4 doubles
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm4
    vaddsd %xmm4, %xmm2, %xmm0      # scalar sum in xmm0

    # Scalar tail (j = rax .. n-1)
.L_scalar_tail:
    cmpq  %rdi, %r11
    jge   .L_row_done

    # load A[i][j], y_1[j]
    movsd (%r9,%r11,8), %xmm4
    movsd (%rcx,%r11,8), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm0              # sum += A * y_1[j]

    # x2[j] += A * y_2[i]
    movsd (%r9,%r11,8), %xmm4
    movsd (%r8,%r10,8), %xmm5
    mulsd %xmm5, %xmm4
    addsd (%rdx,%r11,8), %xmm4
    movsd %xmm4, (%rdx,%r11,8)

    incq  %r11
    jmp   .L_scalar_tail

.L_row_done:
    # x1[i] += sum
    addsd (%rsi,%r10,8), %xmm0
    movsd %xmm0, (%rsi,%r10,8)

    # advance A row pointer by n*8
    imulq $8, %rdi, %rax
    addq  %rax, %r9

    incq  %r10
    cmpq  %rdi, %r10
    jl    .L_row_loop

    vzeroupper
    ret

.L_scalar_only:
    # n < 4: just scalar loops for both products
    xorl  %r10d, %r10d   # i = 0
.L_scalar_row:
    xorps %xmm0, %xmm0   # sum = 0
    movsd (%r8,%r10,8), %xmm1   # y_2[i]
    xorl  %r11d, %r11d   # j = 0
.L_scalar_col:
    cmpq  %rdi, %r11
    jge   .L_scalar_store

    movsd (%r9,%r11,8), %xmm2    # A[i][j]
    movsd (%rcx,%r11,8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0

    # x2[j] += A * y_2[i]
    movsd (%r9,%r11,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd (%rdx,%r11,8), %xmm2
    movsd %xmm2, (%rdx,%r11,8)

    incq  %r11
    jmp   .L_scalar_col

.L_scalar_store:
    addsd (%rsi,%r10,8), %xmm0
    movsd %xmm0, (%rsi,%r10,8)

    addq  $8, %r9   # advance row pointer by 8 (since n < 4, n*8 = 8)
    incq  %r10
    cmpq  %rdi, %r10
    jl    .L_scalar_row

    ret

.L_done:
    ret
