    .text
    .globl syrk
    .type syrk, @function

syrk:
    # Arguments:
    #   rdi = n
    #   rsi = m
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rdx = C
    #   rcx = A

    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save alpha and beta to stack (already in xmm0/xmm1)
    movsd %xmm0, -8(%rbp)   # alpha
    movsd %xmm1, -16(%rbp)  # beta

    # Initialize loop counters
    xorl %r8d, %r8d         # r8 = i (row index)

.Lrow_loop:
    cmpq %r8, %rdi          # if i >= n, done
    jle .Ldone

    # For each i, loop j from 0 to i (inclusive)
    xorl %r9d, %r9d         # r9 = j (column index)

.Lcol_loop:
    cmpq %r8, %r9
    jg .Lnext_row

    # Compute address C[i][j] = C + i*n + j
    movq %r8, %rax          # rax = i
    imulq %rdi, %rax        # rax = i*n
    addq %r9, %rax          # rax = i*n + j
    leaq (%rdx,%rax,8), %r10  # r10 = &C[i][j]

    # Compute base address for A[i][0] = A + i*m
    movq %r8, %rax
    imulq %rsi, %rax        # rax = i*m
    leaq (%rcx,%rax,8), %r11  # r11 = &A[i][0]

    # Compute base address for A[j][0] = A + j*m
    movq %r9, %rax
    imulq %rsi, %rax        # rax = j*m
    leaq (%rcx,%rax,8), %r12  # r12 = &A[j][0]

    # Accumulate sum over k: sum += A[i][k] * A[j][k]
    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0 (vector of 4 doubles)
    xorl %r13d, %r13d             # k = 0

.Lk_loop:
    cmpq %rsi, %r13
    jge .Lfinish_sum

    # Load A[i][k] and A[j][k] (4 doubles at a time)
    vmovupd (%r11,%r13,8), %ymm1
    vmovupd (%r12,%r13,8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0   # sum += A[i][k]*A[j][k]

    addq $4, %r13
    jmp .Lk_loop

.Lfinish_sum:
    # Horizontal sum of ymm0 (4 doubles) -> scalar in xmm3
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # high halves summed
    vmovsd %xmm0, %xmm3            # xmm3 = scalar sum

    # Now compute: result = alpha * sum + beta * C_old
    movsd -8(%rbp), %xmm0          # alpha
    mulsd %xmm3, %xmm0             # alpha * sum

    movsd (%r10), %xmm1            # C_old
    movsd -16(%rbp), %xmm2         # beta
    mulsd %xmm2, %xmm1             # beta * C_old
    addsd %xmm1, %xmm0             # result = alpha*sum + beta*C_old

    movsd %xmm0, (%r10)            # store to C[i][j]

    incl %r9d
    jmp .Lcol_loop

.Lnext_row:
    incq %r8
    jmp .Lrow_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size syrk, .-syrk
