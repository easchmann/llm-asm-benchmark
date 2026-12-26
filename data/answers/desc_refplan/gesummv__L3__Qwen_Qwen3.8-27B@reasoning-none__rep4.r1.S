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
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Set up registers
    movq  %rdi, %r12          # n
    movq  %rsi, %r13          # A row pointer
    movq  %rdx, %r14          # B row pointer
    movq  %r12, %r15
    leaq  (%r15,%r15,3), %rbx
    sarq  $2, %rbx
    imulq $8, %rbx             # rbx = 8 * (n/4) = row advance in bytes for vector part

    # r15 = row index i
    xorl  %r15d, %r15d

.Lrow_loop:
    cmpq  %r12, %r15
    jge   .Ldone

    # For row r15:
    # Compute dot products:
    # sum_A = dot(A_row, x)
    # sum_B = dot(B_row, x)

    # Vectorize over 4 doubles at a time
    # r12 = n, but we need n & -4
    # Let's compute n_vec = n & ~3
    movq  %r12, %rax
    andq  $-4, %rax            # rax = n & -4 (largest multiple of 4 <= n)

    # r13 = A row pointer (already set)
    # r14 = B row pointer (already set)
    # x pointer = r8

    # Accumulators in ymm2, ymm3
    vzeroupper
    vmovapd  %ymm2, %ymm2     # clear ymm2 (accumulator for A)
    vmovapd  %ymm3, %ymm3     # clear ymm3 (accumulator for B)

    # j = 0, step 4
    xorl  %r11d, %r11d        # j = 0

.Lvec_loop:
    cmpq  %rax, %r11
    jge   .Lvec_done

    # Load x[j..j+3], A_row[j..j+3], B_row[j..j+3]
    # x_addr = r8 + r11*8
    # A_addr = r13 + r11*8
    # B_addr = r14 + r11*8

    vmovupd (%r8,%r11,8), %ymm4
    vmulupd (%r13,%r11,8), %ymm5
    vmulupd %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd (%r8,%r11,8), %ymm4
    vmulupd (%r14,%r11,8), %ymm5
    vmulupd %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq  $4, %r11
    jmp   .Lvec_loop

.Lvec_done:
    # Reduce ymm2 (4 doubles) to scalar
    # ymm2: [d0, d1, d2, d3]
    # Sum = d0+d1+d2+d3

    # Horizontal sum for ymm2
    vextractf128  $1, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2     # ymm2: [d0+d2, d1+d3, ?, ?]
    vmovshdup  %ymm2, %ymm4          # ymm4: [d0+d2, d0+d2, d1+d3, d1+d3]
    vaddpd  %ymm4, %ymm2, %ymm2     # ymm2: [d0+d2+d1+d3, ...]
    vmovapd   %ymm2, %xmm2          # xmm2 = sum_A

    # Horizontal sum for ymm3
    vextractf128  $1, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovshdup  %ymm3, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovapd   %ymm3, %xmm3          # xmm3 = sum_B

    # Scalar tail: j from rax to n-1
    movq  %rax, %r11
.Lscalar_loop:
    cmpq  %r12, %r11
    jge   .Lscalar_done

    # Load x[r11], A_row[r11], B_row[r11]
    # A_addr = r13 + r11*8
    # B_addr = r14 + r11*8
    # x_addr = r8 + r11*8

    movsd   (%r13,%r11,8), %xmm4
    mulsd   (%r8,%r11,8), %xmm4
    addsd   %xmm4, %xmm2

    movsd   (%r14,%r11,8), %xmm4
    mulsd   (%r8,%r11,8), %xmm4
    addsd   %xmm4, %xmm3

    incq  %r11
    jmp   .Lscalar_loop

.Lscalar_done:
    # xmm2 = sum_A, xmm3 = sum_B
    # tmp[i] = sum_A
    # y[i] = alpha * sum_A + beta * sum_B

    # tmp_addr = rcx + r15*8
    movsd   %xmm2, (%rcx,%r15,8)

    # y_val = alpha * sum_A + beta * sum_B
    movsd   %xmm2, %xmm4
    mulsd   %xmm0, %xmm4            # alpha * sum_A

    mulsd   %xmm1, %xmm3            # beta * sum_B (xmm3 = sum_B)
    addsd   %xmm3, %xmm4            # alpha*sum_A + beta*sum_B

    movsd   %xmm4, (%r9,%r15,8)

    # Advance row pointers by 8*n
    addq  %rbx, %r13
    addq  %rbx, %r14

    # i++
    incq  %r15
    jmp   .Lrow_loop

.Ldone:
    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret

    .size gesummv, .-gesummv
