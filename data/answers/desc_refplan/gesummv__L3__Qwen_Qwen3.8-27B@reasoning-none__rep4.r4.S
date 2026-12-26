    .globl gesummv
    .type gesummv, @function

gesummv:
    # Arguments (System V):
    # rdi = n
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y
    # xmm0 = alpha
    # xmm1 = beta

    movq  %rdi, %r12          # n
    movq  %rsi, %r13          # A row pointer
    movq  %rdx, %r14          # B row pointer

    # Compute n_vec = n & ~3 (largest multiple of 4 <= n)
    movq  %r12, %r15
    andq  $-4, %r15           # r15 = n & ~3

    # i = 0
    xorl  %r11d, %r11d

.Lrow_loop:
    cmpq  %r12, %r11
    jge   .Ldone

    # For row r11:
    # Compute dot products:
    # sum_A = dot(A_row, x)
    # sum_B = dot(B_row, x)

    # Accumulators in ymm2, ymm3
    vpxor   %ymm2, %ymm2, %ymm2      # clear ymm2 (accumulator for A)
    vpxor   %ymm3, %ymm3, %ymm3      # clear ymm3 (accumulator for B)

    # j = 0, step 4
    xorl  %r13d, %r13d        # j = 0 (using r13 as j counter temporarily)

.Lvec_loop:
    cmpq  %r15, %r13
    jge   .Lvec_done

    # Load x[j..j+3], A_row[j..j+3], B_row[j..j+3]
    vmovupd (%r8,%r13,8), %ymm4
    vmovupd (%r13,%r13,8), %ymm5   # Bug: r13 is j counter, not A pointer
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd (%r8,%r13,8), %ymm4
    vmovupd (%r14,%r13,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq  $4, %r13
    jmp   .Lvec_loop

.Lvec_done:
    # Reduce ymm2 (4 doubles) to scalar
    vextractf128  $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2     # xmm2: [d0+d2, d1+d3]
    movhlps %xmm2, %xmm4            # xmm4: [d1+d3, d1+d3]
    addpd   %xmm4, %xmm2            # xmm2: [d0+d2+d1+d3, ...]

    # Horizontal sum for ymm3
    vextractf128  $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3     # xmm3: [d0+d2, d1+d3]
    movhlps %xmm3, %xmm4            # xmm4: [d1+d3, d1+d3]
    addpd   %xmm4, %xmm3            # xmm3: [d0+d2+d1+d3, ...]

    # Scalar tail: j from r15 to n-1
    movq  %r15, %r13
.Lscalar_loop:
    cmpq  %r12, %r13
    jge   .Lscalar_done

    # Load x[r13], A_row[r13], B_row[r13]
    movsd   (%r13,%r13,8), %xmm4    # Bug: r13 is j, not A pointer
    mulsd   (%r8,%r13,8), %xmm4
    addsd   %xmm4, %xmm2

    movsd   (%r14,%r13,8), %xmm4
    mulsd   (%r8,%r13,8), %xmm4
    addsd   %xmm4, %xmm3

    incq  %r13
    jmp   .Lscalar_loop

.Lscalar_done:
    # xmm2 = sum_A, xmm3 = sum_B
    # tmp[i] = sum_A
    # y[i] = alpha * sum_A + beta * sum_B

    # tmp_addr = rcx + r11*8
    movsd   %xmm2, (%rcx,%r11,8)

    # y_val = alpha * sum_A + beta * sum_B
    movsd   %xmm2, %xmm4
    mulsd   %xmm0, %xmm4            # alpha * sum_A

    mulsd   %xmm1, %xmm3            # beta * sum_B (xmm3 = sum_B)
    addsd   %xmm3, %xmm4            # alpha*sum_A + beta*sum_B

    movsd   %xmm4, (%r9,%r11,8)

    # Advance row pointers by 8*n
    movq  %r12, %rax
    imulq $8, %rax
    addq  %rax, %rsi
    addq  %rax, %rdx

    # i++
    incq  %r11
    jmp   .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size gesummv, .-gesummv
