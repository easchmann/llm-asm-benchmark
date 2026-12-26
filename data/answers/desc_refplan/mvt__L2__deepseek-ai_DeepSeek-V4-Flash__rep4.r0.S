    .text
    .globl mvt
    .type mvt, @function

mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    # We will use r10 = i, r11 = j
    # rax = n & -4 for vector iterations

    movq    %rdi, %r10          # i = 0
    xorl    %r10d, %r10d        # i = 0
    leaq    (,%rdi,8), %r11     # r11 = n * 8 (row stride)
    movq    %rdi, %rax
    andq    $-4, %rax           # rax = n & ~3

.row_loop:
    cmpq    %r10, %rdi
    jle     .done               # if i >= n, done

    # Broadcast y_2[i] into ymm3
    vbroadcastsd (%r8,%r10,8), %ymm3

    # Zero accumulator for x1 dot product
    vxorpd  %ymm2, %ymm2, %ymm2

    # Pointer to current row: r9 already points there (updated each row)
    movq    %r9, %r11           # r11 = ptr into row

    xorl    %r11d, %r11d        # j = 0
    cmpq    %rax, %r11
    jge     .scalar_tail        # if j >= vec_count

.vec_loop:
    cmpq    %rax, %r11
    jge     .scalar_tail

    # Load A[i][j..j+3]
    vmovupd (%r9,%r11,8), %ymm4

    # Load y_1[j..j+3]
    vmovupd (%rcx,%r11,8), %ymm5

    # Update dot product: ymm2 += A * y_1
    vmulpd  %ymm4, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    # Update x2[j..j+3] += A * y_2[i]
    vmulpd  %ymm4, %ymm3, %ymm6
    vmovupd (%rdx,%r11,8), %ymm7   # load x2[j..j+3]
    vaddpd  %ymm7, %ymm6, %ymm6    # x2[j..j+3] + A*bit
    vmovupd %ymm6, (%rdx,%r11,8)   # store back

    addq    $4, %r11
    jmp     .vec_loop

.scalar_tail:
    # Scalar reduction of ymm2 into a double in xmm0 and add to x1[i]
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # xmm0[0] now holds sum

    # Scalar loop for remaining columns
    cmpq    %rdi, %r11
    jge     .after_scalar

.scalar_loop:
    # load A[i][j]
    movsd   (%r9,%r11,8), %xmm4
    # load y_1[j]
    movsd   (%rcx,%r11,8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm0           # sum += A*y_1

    # x2[j] += A * y_2[i]
    movsd   (%r9,%r11,8), %xmm6    # reload A (or keep), cheap
    mulsd   %xmm3, %xmm6           # but ymm3[0] is y2[i]; use scalar xmm3[0]
    # load x2[j]
    movsd   (%rdx,%r11,8), %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%rdx,%r11,8)

    incq    %r11
    cmpq    %rdi, %r11
    jl      .scalar_loop

.after_scalar:
    # Add sum to x1[i]
    movsd   (%rsi,%r10,8), %xmm4
    addsd   %xmm0, %xmm4
    movsd   %xmm4, (%rsi,%r10,8)

    # Advance row pointer: r9 += n*8
    addq    %r11, %r9               # wait: r11 is length already? no, we need n*8
    # Actually r9 was pointing to row start; recompute:
    movq    %rdi, %r11
    shlq    $3, %r11                # r11 = n*8
    addq    %r11, %r9

    incq    %r10
    jmp     .row_loop

.done:
    vzeroupper
    ret
    .size mvt, .-mvt
