.globl atax
.p2align 4
atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    
    # First compute tmp = A * x (m elements)
    # tmp[i] = sum over j of A[i*n + j] * x[j]
    
    xorq %r10, %r10            # i = 0 (row counter for tmp computation)
    
.loop_tmp_row:
    cmpq %rdi, %r10            # i < m?
    jge .end_tmp
    
    # Compute tmp[i] = A[i*n + j] dot x
    xorpd %xmm0, %xmm0       # sum = 0
    xorq %r11, %r11            # j = 0
    
.loop_tmp_col:
    cmpq %rsi, %r11            # j < n?
    jge .tmp_row_done
    
    # A[i*n + j] = A[i*n + j]
    movq %r10, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    
    movsd (%rdx,%rax,8), %xmm1  # xmm1 = A[i*n + j]
    movsd (%rcx,%r11,8), %xmm2  # xmm2 = x[j]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .loop_tmp_col
    
.tmp_row_done:
    movsd %xmm0, (%r9,%r10,8)   # tmp[i] = sum
    
    incq %r10
    jmp .loop_tmp_row
    
.end_tmp:
    # Now compute y = A^T * tmp (n elements)
    # y[j] = sum over i of A[i*n + j] * tmp[i]
    
    xorq %r10, %r10            # j = 0 (column/output counter)
    
.loop_y_col:
    cmpq %rsi, %r10            # j < n?
    jge .end_y
    
    # Compute y[j] = A^T[j] dot tmp
    xorpd %xmm0, %xmm0       # sum = 0
    xorq %r11, %r11            # i = 0
    
.loop_y_row:
    cmpq %rdi, %r11            # i < m?
    jge .y_col_done
    
    # A[i*n + j] = A[i*n + j]
    movq %r11, %rax
    imulq %rsi, %rax
    addq %r10, %rax
    
    movsd (%rdx,%rax,8), %xmm1  # xmm1 = A[i*n + j]
    movsd (%r9,%r11,8), %xmm2   # xmm2 = tmp[i]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .loop_y_row
    
.y_col_done:
    movsd %xmm0, (%r8,%r10,8)   # y[j] = sum
    
    incq %r10
    jmp .loop_y_col
    
.end_y:
    ret
