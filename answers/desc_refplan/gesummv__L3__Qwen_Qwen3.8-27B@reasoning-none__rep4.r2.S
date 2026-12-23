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

    # Save callee-saved registers we will use
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11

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
    vzeroupper
    vmovapd  %ymm2, %ymm2     # clear ymm2 (accumulator for A)
    vmovapd  %ymm3, %ymm3     # clear ymm3 (accumulator for B)

    # j = 0, step 4
    xorl  %r13d, %r13d        # j = 0 (using r13 as j counter temporarily)

.Lvec_loop:
    cmpq  %r15, %r13
    jge   .Lvec_done

    # Load x[j..j+3], A_row[j..j+3], B_row[j..j+3]
    # x_addr = r8 + r13*8
    # A_addr = rsi + r13*8  (rsi still points to current A row)
    # B_addr = rdx + r13*8  (rdx still points to current B row)

    vmovupd (%r8,%r13,8), %ymm4
    vmovupd (%rsi,%r13,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd (%r8,%r13,8), %ymm4
    vmovupd (%rdx,%r13,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq  $4, %r13
    jmp   .Lvec_loop

.Lvec_done:
    # Reduce ymm2 (4 doubles) to scalar
    # ymm2: [d0, d1, d2, d3]
    # Sum = d0+d1+d2+d3

    # Horizontal sum for ymm2
    vextractf128  $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2     # xmm2: [d0+d2, d1+d3]
    # Now we have the sum of upper and lower halves in xmm2
    # But we need to sum d0+d1+d2+d3
    # Actually, let me redo this properly
    
    # Redo horizontal sum for ymm2
    vzeroupper
    vmovapd  %ymm2, %ymm2
    vextractf128  $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2     # xmm2: [d0+d2, d1+d3]
    # Swap d1+d3 to position 0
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
    # A_addr = rsi + r13*8
    # B_addr = rdx + r13*8
    # x_addr = r8 + r13*8

    movsd   (%rsi,%r13,8), %xmm4
    mulsd   (%r8,%r13,8), %xmm4
    addsd   %xmm4, %xmm2

    movsd   (%rdx,%r13,8), %xmm4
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
    popq  %r11
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    ret

    .size gesummv, .-gesummv
