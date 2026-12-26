.globl bicg
.text
bicg:
    # Arguments:
    # rdi = m (long)
    # rsi = n (long)
    # rdx = A (const double *, n x m matrix, row-major)
    # rcx = s (double *, m elements, output)
    # r8 = q (double *, n elements, output)
    # r9 = p (const double *, m elements)
    # [rsp + 8] = r (const double *, n elements)
    
    pushq %rbp
    movq %rsp, %rbp
    
    # Initialize s to all zeros
    xorq %r10, %r10
.init_s:
    cmpq %rdi, %r10
    jge .init_s_done
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rcx, %r10, 8)
    incq %r10
    jmp .init_s
    
.init_s_done:
    
    # Main computation loop over rows of A
    xorq %r10, %r10  # i = 0 (row index)
.loop_rows:
    cmpq %rsi, %r10
    jge .loop_rows_done
    
    # Get r[i]
    movq 16(%rsp), %rax  # rax = pointer to r
    movsd (%rax, %r10, 8), %xmm3  # xmm3 = r[i]
    
    # Initialize q[i] = 0
    xorpd %xmm0, %xmm0
    
    # Process each column j
    xorq %r11, %r11  # j = 0 (column index)
.loop_cols:
    cmpq %rdi, %r11
    jge .loop_cols_done
    
    # Calculate offset: i*m + j (in element indices)
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    
    # Load A[i*m + j]
    movsd (%rdx, %rax, 8), %xmm1
    
    # Load p[j]
    movsd (%r9, %r11, 8), %xmm2
    
    # q[i] += A[i*m + j] * p[j]
    movsd %xmm1, %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm0
    
    # s[j] += A[i*m + j] * r[i]
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5
    movsd (%rcx, %r11, 8), %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, (%rcx, %r11, 8)
    
    incq %r11
    jmp .loop_cols
    
.loop_cols_done:
    # Store q[i]
    movsd %xmm0, (%r8, %r10, 8)
    
    incq %r10
    jmp .loop_rows
    
.loop_rows_done:
    popq %rbp
    ret
