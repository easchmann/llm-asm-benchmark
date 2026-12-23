.globl gesummv
gesummv:
    # Arguments:
    # rdi: n (long)
    # xmm0: alpha (double)
    # xmm1: beta (double)
    # rsi: A (const double *)
    # rdx: B (const double *)
    # rcx: tmp (double *)
    # r8: x (const double *)
    # r9: y (double *)
    
    push %rbp
    mov %rsp, %rbp
    sub $16, %rsp             # Allocate space for alpha and beta
    
    movsd %xmm0, -8(%rbp)     # Save alpha at [rbp-8]
    movsd %xmm1, -16(%rbp)    # Save beta at [rbp-16]
    
    xor %r10, %r10            # r10 = i = 0
    
.loop_i:
    cmp %rdi, %r10            # if i >= n
    jge .done
    
    # Initialize accumulators
    xorpd %xmm2, %xmm2        # xmm2 = sum(A[i][j] * x[j])
    xorpd %xmm3, %xmm3        # xmm3 = sum(B[i][j] * x[j])
    xor %r11, %r11            # r11 = j = 0
    
.loop_j:
    cmp %rdi, %r11            # if j >= n
    jge .end_loop_j
    
    # Calculate offset: (i*n + j) * 8
    mov %r10, %rax            # rax = i
    imul %rdi, %rax           # rax = i * n
    add %r11, %rax            # rax = i*n + j
    shl $3, %rax              # rax = (i*n + j) * 8
    
    # Load A[i][j], B[i][j], x[j]
    movsd (%rsi, %rax), %xmm4 # xmm4 = A[i][j]
    movsd (%rdx, %rax), %xmm5 # xmm5 = B[i][j]
    movsd (%r8, %r11, 8), %xmm6 # xmm6 = x[j]
    
    # Update A*x accumulator
    movsd %xmm4, %xmm7        # xmm7 = A[i][j]
    mulsd %xmm6, %xmm7        # xmm7 = A[i][j] * x[j]
    addsd %xmm7, %xmm2        # xmm2 += A[i][j] * x[j]
    
    # Update B*x accumulator
    mulsd %xmm6, %xmm5        # xmm5 = B[i][j] * x[j]
    addsd %xmm5, %xmm3        # xmm3 += B[i][j] * x[j]
    
    inc %r11
    jmp .loop_j
    
.end_loop_j:
    # Calculate offset for y[i] and tmp[i]: i * 8
    mov %r10, %rax
    shl $3, %rax              # rax = i * 8
    
    # Store tmp[i] = xmm2
    movsd %xmm2, (%rcx, %rax)
    
    # Compute y[i] = alpha * xmm2 + beta * xmm3
    movsd -8(%rbp), %xmm0     # xmm0 = alpha
    mulsd %xmm2, %xmm0        # xmm0 = alpha * xmm2
    
    movsd -16(%rbp), %xmm1    # xmm1 = beta
    mulsd %xmm3, %xmm1        # xmm1 = beta * xmm3
    
    addsd %xmm1, %xmm0        # xmm0 += beta * xmm3
    movsd %xmm0, (%r9, %rax)  # y[i] = xmm0
    
    inc %r10
    jmp .loop_i
    
.done:
    add $16, %rsp
    pop %rbp
    ret
