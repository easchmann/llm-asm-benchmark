.globl bicg
bicg:
    # Arguments (System V AMD64 ABI):
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # Stack at entry: [rsp] = return address, [rsp+8] = r
    
    pushq %r12                      # Save r12 (callee-saved)
    movq 16(%rsp), %r10             # r10 = r pointer
    pxor %xmm0, %xmm0               # xmm0 = 0.0
    
    # Compute q = A * p
    # q[i] = sum_j A[i*m + j] * p[j] for i = 0..n-1
    xorq %r11, %r11                 # r11 = i (row index)
    
q_row_loop:
    cmpq %rsi, %r11
    jge q_done
    
    movsd %xmm0, %xmm1              # accumulator for q[i] = 0.0
    xorq %r12, %r12                 # r12 = j (column index)
    
q_col_loop:
    cmpq %rdi, %r12
    jge q_col_end
    
    # Calculate index: i*m + j
    movq %r11, %rax
    imulq %rdi, %rax
    addq %r12, %rax
    
    # Load A[i*m + j] and p[j], multiply and accumulate
    movsd (%rdx, %rax, 8), %xmm2    # A[i*m + j]
    movsd (%r9, %r12, 8), %xmm3     # p[j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    incq %r12
    jmp q_col_loop
    
q_col_end:
    movsd %xmm1, (%r8, %r11, 8)     # q[i] = xmm1
    incq %r11
    jmp q_row_loop
    
q_done:
    # Compute s = A^T * r
    # s[j] = sum_i A[i*m + j] * r[i] for j = 0..m-1
    xorq %r11, %r11                 # r11 = j (column index)
    
s_col_loop:
    cmpq %rdi, %r11
    jge s_done
    
    movsd %xmm0, %xmm1              # accumulator for s[j] = 0.0
    xorq %r12, %r12                 # r12 = i (row index)
    
s_row_loop:
    cmpq %rsi, %r12
    jge s_row_end
    
    # Calculate index: i*m + j
    movq %r12, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    
    # Load A[i*m + j] and r[i], multiply and accumulate
    movsd (%rdx, %rax, 8), %xmm2    # A[i*m + j]
    movsd (%r10, %r12, 8), %xmm3    # r[i]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    incq %r12
    jmp s_row_loop
    
s_row_end:
    movsd %xmm1, (%rcx, %r11, 8)    # s[j] = xmm1
    incq %r11
    jmp s_col_loop
    
s_done:
    popq %r12                       # Restore r12
    ret
