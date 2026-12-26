.globl atax

.text
atax:
    # Arguments (System V calling convention):
    # rdi = m (rows)
    # rsi = n (cols)
    # rdx = A (m x n matrix, row-major)
    # rcx = x (n elements)
    # r8 = y (n elements, output)
    # r9 = tmp (m elements, scratch)
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp
    
    movq %rdi, %r12        # r12 = m
    movq %rsi, %r13        # r13 = n
    movq %rdx, %r14        # r14 = A
    movq %rcx, %r15        # r15 = x
    
    # Step 1: Compute tmp = A * x
    # tmp[i] = sum(A[i,j] * x[j] for j in 0..n-1)
    
    xorq %r10, %r10        # r10 = i (row index for tmp)
    
.loop_tmp_rows:
    cmpq %r12, %r10
    jge .tmp_done
    
    # Compute tmp[i] for row i
    xorpd %xmm0, %xmm0     # xmm0 = 0.0 (accumulator for tmp[i])
    xorq %r11, %r11        # r11 = j (column index)
    
.loop_tmp_cols:
    cmpq %r13, %r11
    jge .tmp_row_done
    
    # Load A[i*n + j]
    movq %r10, %rax
    imulq %r13, %rax
    addq %r11, %rax
    movsd (%r14, %rax, 8), %xmm1   # xmm1 = A[i*n + j]
    
    # Load x[j]
    movsd (%r15, %r11, 8), %xmm2   # xmm2 = x[j]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .loop_tmp_cols
    
.tmp_row_done:
    # Store tmp[i]
    movsd %xmm0, (%r9, %r10, 8)
    incq %r10
    jmp .loop_tmp_rows
    
.tmp_done:
    # Step 2: Compute y = A^T * tmp
    # y[j] = sum(A[i,j] * tmp[i] for i in 0..m-1)
    
    xorq %r10, %r10        # r10 = j (column index for y)
    
.loop_y_cols:
    cmpq %r13, %r10
    jge .y_done
    
    # Compute y[j] for column j
    xorpd %xmm0, %xmm0     # xmm0 = 0.0 (accumulator for y[j])
    xorq %r11, %r11        # r11 = i (row index)
    
.loop_y_rows:
    cmpq %r12, %r11
    jge .y_col_done
    
    # Load A[i*n + j]
    movq %r11, %rax
    imulq %r13, %rax
    addq %r10, %rax
    movsd (%r14, %rax, 8), %xmm1   # xmm1 = A[i*n + j]
    
    # Load tmp[i]
    movsd (%r9, %r11, 8), %xmm2    # xmm2 = tmp[i]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .loop_y_rows
    
.y_col_done:
    # Store y[j]
    movsd %xmm0, (%r8, %r10, 8)
    incq %r10
    jmp .loop_y_cols
    
.y_done:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
