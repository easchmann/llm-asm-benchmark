.globl mvt
mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    # Use only caller-saved registers

    testq %rdi, %rdi
    jle   .L_done

    movq  %rdi, %rax
    andq  $-4, %rax         # rax = n & ~3, number of vector columns

    xorl  %r10d, %r10d      # i = 0 (row index)

.L_row_loop:
    # r9 points to current row of A
    vxorpd %ymm2, %ymm2, %ymm2      # ymm2 = 0 (dot product accumulator)
    vbroadcastsd (%r8,%r10,8), %ymm3 # ymm3 = y_2[i] broadcast

    xorl  %r11d, %r11d              # j = 0 (column index)

    # Vector part
    cmpq  %rax, %r11
    jge   .L_scalar_tail

.L_vec_col_loop:
    # Load A[i][j..j+3]
    vmovupd (%r9,%r11,8), %ymm4
    # Load y_1[j..j+3]
    vmovupd (%rcx,%r11,8), %ymm5

    # ymm2 += A * y_1[j..j+3]
    vmulpd %ymm5, %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # x2[j..j+3] += A * y_2[i]
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd (%rdx,%r11,8), %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r11,8)

    addq  $4, %r11
    cmpq  %rax, %r11
    jl    .L_vec_col_loop

.L_scalar_tail:
    # Reduce ymm2 to scalar sum
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm4
    vaddsd %xmm4, %xmm2, %xmm0      # scalar sum in xmm0

    # Scalar tail columns
    cmpq  %rdi, %r11
    jge   .L_row_done

.L_scalar_col:
    movsd (%r9,%r11,8), %xmm4       # A[i][j]
    movsd (%rcx,%r11,8), %xmm5      # y_1[j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm0              # sum += A * y_1[j]

    # x2[j] += A * y_2[i]
    movsd (%r9,%r11,8), %xmm4
    movsd (%r8,%r10,8), %xmm5
    mulsd %xmm5, %xmm4
    addsd (%rdx,%r11,8), %xmm4
    movsd %xmm4, (%rdx,%r11,8)

    incq  %r11
    cmpq  %rdi, %r11
    jl    .L_scalar_col

.L_row_done:
    # x1[i] += sum
    addsd (%rsi,%r10,8), %xmm0
    movsd %xmm0, (%rsi,%r10,8)

    # advance A pointer by n*8
    imulq $8, %rdi, %rax
    addq  %rax, %r9

    incq  %r10
    cmpq  %rdi, %r10
    jl    .L_row_loop

    vzeroupper
    ret

.L_done:
    ret
