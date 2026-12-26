.globl gesummv
gesummv:
    # Calling convention (System V AMD64 ABI):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    # Save callee-saved registers
    push %r12
    push %r13
    
    # Compute tmp = alpha * A * x
    xor %r10, %r10        # i = 0
    
.Louter_a:
    cmp %rdi, %r10
    jge .Lafter_a
    
    # Compute base address for row i of A
    mov %r10, %r11
    imul %rdi, %r11       # r11 = i * n
    shl $3, %r11          # r11 = i * n * 8 (byte offset)
    add %rsi, %r11        # r11 = &A[i*n]
    
    xorpd %xmm2, %xmm2    # accumulator = 0
    xor %r12, %r12        # j = 0
    
.Linner_a:
    cmp %rdi, %r12
    jge .Linner_a_done
    
    # Compute A[i*n + j] * x[j] and add to accumulator
    mov %r12, %r13
    shl $3, %r13          # r13 = j * 8
    movsd (%r11, %r13), %xmm3   # xmm3 = A[i*n + j]
    movsd (%r8, %r13), %xmm4    # xmm4 = x[j]
    
    mulsd %xmm4, %xmm3    # xmm3 = A[i*n+j] * x[j]
    addsd %xmm3, %xmm2    # accumulate
    
    inc %r12
    jmp .Linner_a
    
.Linner_a_done:
    # Store alpha * (A*x)[i] in tmp[i]
    mulsd %xmm0, %xmm2
    mov %r10, %r13
    shl $3, %r13
    movsd %xmm2, (%rcx, %r13)
    
    inc %r10
    jmp .Louter_a
    
.Lafter_a:
    # Compute y = beta * B * x + tmp
    xor %r10, %r10        # i = 0
    
.Louter_b:
    cmp %rdi, %r10
    jge .Ldone
    
    # Compute base address for row i of B
    mov %r10, %r11
    imul %rdi, %r11       # r11 = i * n
    shl $3, %r11          # r11 = i * n * 8
    add %rdx, %r11        # r11 = &B[i*n]
    
    xorpd %xmm2, %xmm2    # accumulator = 0
    xor %r12, %r12        # j = 0
    
.Linner_b:
    cmp %rdi, %r12
    jge .Linner_b_done
    
    # Compute B[i*n + j] * x[j] and add to accumulator
    mov %r12, %r13
    shl $3, %r13          # r13 = j * 8
    movsd (%r11, %r13), %xmm3   # xmm3 = B[i*n + j]
    movsd (%r8, %r13), %xmm4    # xmm4 = x[j]
    
    mulsd %xmm4, %xmm3    # xmm3 = B[i*n+j] * x[j]
    addsd %xmm3, %xmm2    # accumulate
    
    inc %r12
    jmp .Linner_b
    
.Linner_b_done:
    # Compute y[i] = beta * (B*x)[i] + tmp[i]
    mulsd %xmm1, %xmm2    # scale by beta
    mov %r10, %r13
    shl $3, %r13
    movsd (%rcx, %r13), %xmm3    # load tmp[i]
    addsd %xmm3, %xmm2           # add to beta*B*x[i]
    movsd %xmm2, (%r9, %r13)     # store y[i]
    
    inc %r10
    jmp .Louter_b
    
.Ldone:
    pop %r13
    pop %r12
    ret
