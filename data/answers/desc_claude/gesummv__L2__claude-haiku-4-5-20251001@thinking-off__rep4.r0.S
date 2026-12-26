.global gesummv

# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
# Arguments (System V calling convention for x86-64):
# rdi = n
# xmm0 = alpha
# xmm1 = beta
# rsi = A
# rdx = B
# rcx = tmp
# r8 = x
# r9 = y

gesummv:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12        # r12 = n
    movsd %xmm0, -8(%rbp) # [rbp-8] = alpha
    movsd %xmm1, -16(%rbp) # [rbp-16] = beta
    mov %rsi, %r13        # r13 = A
    mov %rdx, %r14        # r14 = B
    mov %rcx, %r15        # r15 = tmp
    mov %r8, %rbx         # rbx = x
    mov %r9, %r10         # r10 = y
    
    # Compute tmp = A * x (matrix-vector multiplication)
    xor %r11, %r11        # r11 = i (row counter)
    
.loop_row_A:
    cmp %r12, %r11
    jge .done_A_mult
    
    # Compute tmp[i] = sum(A[i,j] * x[j] for j in 0..n-1)
    pxor %xmm2, %xmm2      # xmm2 = accumulator (initialized to 0.0)
    xor %rax, %rax         # rax = j (column counter)
    
.loop_col_A:
    cmp %r12, %rax
    jge .done_col_A
    
    # A[i,j] is at A + (i*n + j)*8
    mov %r11, %rcx
    imul %r12, %rcx
    add %rax, %rcx
    shl $3, %rcx
    movsd (%r13,%rcx), %xmm3  # xmm3 = A[i,j]
    
    # x[j] is at x + j*8
    movsd (%rbx,%rax,8), %xmm4 # xmm4 = x[j]
    
    # Accumulate: xmm2 += A[i,j] * x[j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rax
    jmp .loop_col_A
    
.done_col_A:
    # Store tmp[i] = xmm2
    movsd %xmm2, (%r15,%r11,8)
    inc %r11
    jmp .loop_row_A
    
.done_A_mult:
    # Now compute y = alpha * tmp + beta * B * x
    xor %r11, %r11        # r11 = i (row counter)
    
.loop_row_y:
    cmp %r12, %r11
    jge .done_y_comp
    
    # Compute B*x contribution: sum(B[i,j] * x[j] for j in 0..n-1)
    pxor %xmm2, %xmm2      # xmm2 = accumulator for B*x
    xor %rax, %rax         # rax = j (column counter)
    
.loop_col_B:
    cmp %r12, %rax
    jge .done_col_B
    
    # B[i,j] is at B + (i*n + j)*8
    mov %r11, %rcx
    imul %r12, %rcx
    add %rax, %rcx
    shl $3, %rcx
    movsd (%r14,%rcx), %xmm3  # xmm3 = B[i,j]
    
    # x[j] is at x + j*8
    movsd (%rbx,%rax,8), %xmm4 # xmm4 = x[j]
    
    # Accumulate: xmm2 += B[i,j] * x[j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rax
    jmp .loop_col_B
    
.done_col_B:
    # Now compute y[i] = alpha * tmp[i] + beta * (B*x)[i]
    movsd -8(%rbp), %xmm3   # xmm3 = alpha
    movsd (%r15,%r11,8), %xmm4 # xmm4 = tmp[i]
    mulsd %xmm4, %xmm3      # xmm3 = alpha * tmp[i]
    
    movsd -16(%rbp), %xmm4  # xmm4 = beta
    mulsd %xmm2, %xmm4      # xmm4 = beta * (B*x)[i]
    
    addsd %xmm4, %xmm3      # xmm3 = alpha * tmp[i] + beta * (B*x)[i]
    
    # Store y[i] = xmm3
    movsd %xmm3, (%r10,%r11,8)
    
    inc %r11
    jmp .loop_row_y
    
.done_y_comp:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
