    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Register usage:
    #   rdi = n (original), will move to r12
    #   xmm0 = alpha
    #   xmm1 = beta  
    #   rsi = A, will move to r13
    #   rdx = B, will move to r14
    #   rcx = tmp, will move to r15
    #   r8  = x
    #   r9  = y
    #   r10 = i (row index)
    #   r11 = j (column index)

    movq %rdi, %r12          # n
    movq %rsi, %r13          # A
    movq %rdx, %r14          # B
    movq %rcx, %r15          # tmp

    xorq %r10, %r10          # i = 0

.Lrow_loop:
    cmpq %r12, %r10
    jge .Ldone

    # Compute row pointers
    movq %r10, %rax
    imulq %r12, %rax          # i*n
    leaq (%r13,%rax,8), %rcx  # A + i*n*8
    leaq (%r14,%rax,8), %rdx  # B + i*n*8

    # Initialize accumulators to zero
    vxorpd %ymm2, %ymm2, %ymm2   # sum_tmp vector
    vxorpd %ymm3, %ymm3, %ymm3   # sum_y vector

    xorq %r11, %r11              # j = 0

    # Main loop - process 4 elements at a time
.Linner_vec:
    movq %r11, %rax
    addq $4, %rax
    cmpq %r12, %rax
    jg .Linner_scalar            # if j+4 > n, go scalar

    # Load x[j..j+3]
    vmovupd (%r8,%r11,8), %ymm4

    # A row: load and multiply
    vmovupd (%rcx,%r11,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm6
    vaddpd %ymm6, %ymm2, %ymm2

    # B row: load and multiply
    vmovupd (%rdx,%r11,8), %ymm7
    vmulpd %ymm4, %ymm7, %ymm8
    vaddpd %ymm8, %ymm3, %ymm3

    addq $4, %r11
    jmp .Linner_vec

.Linner_scalar:
    cmpq %r12, %r11
    jge .Lreduce

    # Scalar operations
    movsd (%r8,%r11,8), %xmm4   # x[j]
    
    # A[i][j] * x[j]
    movsd (%rcx,%r11,8), %xmm5
    mulsd %xmm4, %xmm5
    vaddsd %xmm5, %xmm2, %xmm2
    
    # B[i][j] * x[j]  
    movsd (%rdx,%r11,8), %xmm6
    mulsd %xmm4, %xmm6
    vaddsd %xmm6, %xmm3, %xmm3

    incq %r11
    jmp .Linner_scalar

.Lreduce:
    # Horizontal sum for tmp (ymm2)
    vextractf128 $1, %ymm2, %xmm6
    vaddpd %xmm6, %xmm2, %xmm2
    vmovddup %xmm2, %xmm6
    vaddpd %xmm6, %xmm2, %xmm2   # tmp_sum in lower double
    
    # Horizontal sum for y (ymm3)
    vextractf128 $1, %ymm3, %xmm7
    vaddpd %xmm7, %xmm3, %xmm3
    vmovddup %xmm3, %xmm7
    vaddpd %xmm7, %xmm3, %xmm3   # y_sum in lower double

    # Compute tmp[i]
    movsd %xmm2, (%r15,%r10,8)   # store tmp[i]

    # Compute y[i] = alpha * tmp[i] + beta * y_sum
    mulsd %xmm0, %xmm2           # alpha * tmp[i]
    mulsd %xmm1, %xmm3           # beta * y_sum
    vaddsd %xmm2, %xmm3, %xmm4   # result
    movsd %xmm4, (%r9,%r10,8)    # store y[i]

    incq %r10
    jmp .Lrow_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret
    .size gesummv, .-gesummv
