.globl gesummv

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
    push %rbx
    push %r12
    
    # Save arguments in registers we'll preserve
    mov %rdi, %r12        # r12 = n
    mov %rsi, %rbx        # rbx = A
    
    # Compute tmp = A * x (matrix-vector multiplication)
    xor %r10, %r10        # r10 = i (row counter)
    
.loop_row_A:
    cmp %r12, %r10
    jge .done_A_mult
    
    # Compute tmp[i] = sum(A[i,j] * x[j] for j in 0..n-1)
    pxor %xmm2, %xmm2      # xmm2 = accumulator (initialized to 0.0)
    xor %r11, %r11         # r11 = j (column counter)
    
.loop_col_A:
    cmp %r12, %r11
    jge .done_col_A
    
    # A[i,j] is at A + (i*n + j)*8
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    shl $3, %rax
    movsd (%rbx,%rax), %xmm3  # xmm3 = A[i,j]
    
    # x[j] is at x + j*8
    movsd (%r8,%r11,8), %xmm4 # xmm4 = x[j]
    
    # Accumulate: xmm2 += A[i,j] * x[j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r11
    jmp .loop_col_A
    
.done_col_A:
    # Store tmp[i] = xmm2
    movsd %xmm2, (%rcx,%r10,8)
    inc %r10
    jmp .loop_row_A
    
.done_A_mult:
    # Now compute y = alpha * tmp + beta * B * x
    xor %r10, %r10        # r10 = i (row counter)
    
.loop_row_y:
    cmp %r12, %r10
    jge .done_y_comp
    
    # Compute B*x contribution: sum(B[i,j] * x[j] for j in 0..n-1)
    pxor %xmm2, %xmm2      # xmm2 = accumulator for B*x
    xor %r11, %r11         # r11 = j (column counter)
    
.loop_col_B:
    cmp %r12, %r11
    jge .done_col_B
    
    # B[i,j] is at B + (i*n + j)*8
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    shl $3, %rax
    movsd (%rdx,%rax), %xmm3  # xmm3 = B[i,j]
    
    # x[j] is at x + j*8
    movsd (%r8,%r11,8), %xmm4 # xmm4 = x[j]
    
    # Accumulate: xmm2 += B[i,j] * x[j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r11
    jmp .loop_col_B
    
.done_col_B:
    # Now compute y[i] = alpha * tmp[i] + beta * (B*x)[i]
    movsd (%rcx,%r10,8), %xmm3 # xmm3 = tmp[i]
    mulsd %xmm0, %xmm3         # xmm3 = alpha * tmp[i]
    
    movsd %xmm2, %xmm4         # xmm4 = (B*x)[i]
    mulsd %xmm1, %xmm4         # xmm4 = beta * (B*x)[i]
    
    addsd %xmm4, %xmm3         # xmm3 = alpha * tmp[i] + beta * (B*x)[i]
    
    # Store y[i] = xmm3
    movsd %xmm3, (%r9,%r10,8)
    
    inc %r10
    jmp .loop_row_y
    
.done_y_comp:
    pop %r12
    pop %rbx
    ret
