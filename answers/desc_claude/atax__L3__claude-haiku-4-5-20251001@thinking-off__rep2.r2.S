.globl atax
.text
atax:
    # Arguments (System V AMD64 ABI):
    # rdi = m (number of rows in A)
    # rsi = n (number of columns in A)
    # rdx = A (m x n matrix, row-major)
    # rcx = x (vector of length n)
    # r8  = y (vector of length n, output)
    # r9  = tmp (vector of length m, scratch)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments for later
    mov %rdi, %r12       # m
    mov %rsi, %r13      # n
    mov %rdx, %r14      # A
    mov %rcx, %r15      # x
    mov %r8, %rbx       # y
    mov %r9, %r10       # tmp
    
    # Step 1: Compute tmp = A * x (m elements)
    # tmp[i] = sum over j of A[i*n + j] * x[j]
    
    xor %rax, %rax      # i = 0 (row counter)
    
.loop_rows:
    cmp %rax, %r12
    jge .rows_done
    
    # Compute tmp[i] for row i
    pxor %xmm0, %xmm0   # accumulator for tmp[i]
    xor %r11, %r11      # j = 0 (column counter) - use r11 instead of rcx
    
.loop_cols:
    cmp %r11, %r13
    jge .col_done
    
    # A[i*n + j] is at r14 + (i*n + j)*8
    mov %rax, %rcx
    imul %r13, %rcx     # i*n
    add %r11, %rcx      # i*n + j
    shl $3, %rcx        # (i*n + j)*8
    
    movsd (%r14, %rcx), %xmm1  # A[i*n + j]
    movsd (%r15, %r11, 8), %xmm2  # x[j]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp .loop_cols
    
.col_done:
    # Store tmp[i]
    movsd %xmm0, (%r10, %rax, 8)
    
    inc %rax
    jmp .loop_rows
    
.rows_done:
    # Step 2: Compute y = A^T * tmp (n elements)
    # y[j] = sum over i of A[i*n + j] * tmp[i]
    
    xor %rax, %rax      # j = 0 (column counter)
    
.loop_cols2:
    cmp %rax, %r13
    jge .cols2_done
    
    # Compute y[j] for column j
    pxor %xmm0, %xmm0   # accumulator for y[j]
    xor %r11, %r11      # i = 0 (row counter) - use r11 instead of rcx
    
.loop_rows2:
    cmp %r11, %r12
    jge .row2_done
    
    # A[i*n + j] is at r14 + (i*n + j)*8
    mov %r11, %rcx
    imul %r13, %rcx     # i*n
    add %rax, %rcx      # i*n + j
    shl $3, %rcx        # (i*n + j)*8
    
    movsd (%r14, %rcx), %xmm1  # A[i*n + j]
    movsd (%r10, %r11, 8), %xmm2  # tmp[i]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp .loop_rows2
    
.row2_done:
    # Store y[j]
    movsd %xmm0, (%rbx, %rax, 8)
    
    inc %rax
    jmp .loop_cols2
    
.cols2_done:
    # Restore registers and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
