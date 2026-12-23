.globl mvt
mvt:
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    # We will use:
    #   r10 = outer loop index i
    #   r11 = inner loop index j
    #   r12 = row pointer (A + i*n)
    #   r13 = temporary
    #   r14 = temporary
    #   r15 = temporary

    # Pass 1: x1 += A * y1
    xor %r10, %r10                    # i = 0
.L1_outer:
    cmp %rdi, %r10
    jae .L1_done

    # Compute row_ptr = A + i*n
    mov %r10, %r13
    imul %rdi, %r13                   # r13 = i * n
    lea (%r9,%r13,8), %r12            # r12 = A + i*n*8

    # Initialize accumulator to zero
    vxorpd %ymm0, %ymm0, %ymm0        # accumulator vector

    # Inner loop over j
    xor %r11, %r11                    # j = 0
.L1_inner:
    # Check if we can do a vector of 4
    lea 3(%r11), %r13                 # temp = j+3
    cmp %rdi, %r13
    jae .L1_remainder

    # Load A row[i][j..j+3] and y1[j..j+3]
    vmovupd (%r12,%r11,8), %ymm1
    vmovupd (%rcx,%r11,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    add $4, %r11
    jmp .L1_inner

.L1_remainder:
    # Remaining elements (0-3)
.L1_remscalar:
    cmp %rdi, %r11
    jae .L1_row_done

    movsd (%r12,%r11,8), %xmm1
    movsd (%rcx,%r11,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %r11
    jmp .L1_remscalar

.L1_row_done:
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0        # now xmm0 = [acc0+acc2, acc1+acc3]
    vpshufd $0xEE, %xmm0, %xmm1       # [acc1+acc3, acc0+acc2]
    vaddsd %xmm1, %xmm0, %xmm0        # xmm0 low = total sum

    # Add to x1[i]
    movsd (%rsi,%r10,8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%r10,8)

    inc %r10
    jmp .L1_outer

.L1_done:

    # Pass 2: x2 += A^T * y2
    xor %r10, %r10                    # i = 0
.L2_outer:
    cmp %rdi, %r10
    jae .L2_done

    # Load scalar y2[i]
    movsd (%r8,%r10,8), %xmm0
    vbroadcastsd %xmm0, %ymm3         # ymm3 = broadcast of y2[i]

    # Compute row_ptr = A + i*n
    mov %r10, %r13
    imul %rdi, %r13
    lea (%r9,%r13,8), %r12            # r12 = A + i*n*8

    # Inner loop over j
    xor %r11, %r11                    # j = 0
.L2_inner:
    lea 3(%r11), %r13
    cmp %rdi, %r13
    jae .L2_remainder

    # Load A row[i][j..j+3]
    vmovupd (%r12,%r11,8), %ymm1
    vmulpd %ymm3, %ymm1, %ymm1        # multiply by scalar

    # Load x2[j..j+3], add, store
    vmovupd (%rdx,%r11,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r11,8)

    add $4, %r11
    jmp .L2_inner

.L2_remainder:
.L2_remscalar:
    cmp %rdi, %r11
    jae .L2_row_done

    movsd (%r12,%r11,8), %xmm1
    mulsd %xmm0, %xmm1                # multiply by scalar y2[i]
    movsd (%rdx,%r11,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rdx,%r11,8)

    inc %r11
    jmp .L2_remscalar

.L2_row_done:
    inc %r10
    jmp .L2_outer

.L2_done:

    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
