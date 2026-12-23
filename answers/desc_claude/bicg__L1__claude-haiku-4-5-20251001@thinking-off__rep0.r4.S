.globl bicg

bicg:
    # Arguments (System V AMD64 ABI):
    # rdi = m
    # rsi = n
    # rdx = A (pointer to n x m matrix, row-major)
    # rcx = s (pointer, m elements)
    # r8 = q (pointer, n elements)
    # r9 = p (pointer, m elements)
    # 8(%rsp) = r (pointer, n elements)
    
    # Preserve callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    
    # Load r pointer from stack (7th argument)
    # After 4 pushes (32 bytes), return address is at 32(%rsp)
    mov 32(%rsp), %r10   # r10 = r
    
    # m = rdi, n = rsi, A = rdx, s = rcx, q = r8, p = r9, r = r10
    
    # Initialize s array to 0
    pxor %xmm15, %xmm15  # xmm15 = 0.0
    xor %rbx, %rbx       # rbx = counter for s initialization
    
.init_s_loop:
    cmp %rbx, %rdi
    jge .init_s_done
    movsd %xmm15, (%rcx, %rbx, 8)
    inc %rbx
    jmp .init_s_loop
    
.init_s_done:
    # Main loop over rows i (0 to n-1)
    xor %r12, %r12       # r12 = i (current row)
    
.row_loop:
    cmp %r12, %rsi
    jge .row_loop_done
    
    # Load r[i]
    movsd (%r10, %r12, 8), %xmm0  # xmm0 = r[i]
    
    # Compute q[i] = sum over j of A[i][j] * p[j]
    pxor %xmm1, %xmm1   # xmm1 = 0.0 (accumulator for q[i])
    
    # Inner loop over columns j (0 to m-1)
    xor %r13, %r13      # r13 = j
    
.col_loop_q:
    cmp %r13, %rdi
    jge .col_loop_q_done
    
    # Calculate index into A: A[i*m + j]
    mov %r12, %r14
    imul %rdi, %r14
    add %r13, %r14
    
    # Load A[i][j]
    movsd (%rdx, %r14, 8), %xmm2  # xmm2 = A[i][j]
    
    # Load p[j]
    movsd (%r9, %r13, 8), %xmm3   # xmm3 = p[j]
    
    # Multiply and accumulate
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r13
    jmp .col_loop_q
    
.col_loop_q_done:
    # Store q[i]
    movsd %xmm1, (%r8, %r12, 8)
    
    # Now update s array: for each column j, s[j] += r[i] * A[i][j]
    xor %r13, %r13      # r13 = j
    
.col_loop_s:
    cmp %r13, %rdi
    jge .col_loop_s_done
    
    # Calculate index into A: A[i*m + j]
    mov %r12, %r14
    imul %rdi, %r14
    add %r13, %r14
    
    # Load A[i][j]
    movsd (%rdx, %r14, 8), %xmm2  # xmm2 = A[i][j]
    
    # Multiply by r[i]
    mulsd %xmm0, %xmm2  # xmm2 = r[i] * A[i][j]
    
    # Load s[j] and add
    movsd (%rcx, %r13, 8), %xmm3  # xmm3 = s[j]
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rcx, %r13, 8)  # s[j] += r[i] * A[i][j]
    
    inc %r13
    jmp .col_loop_s
    
.col_loop_s_done:
    inc %r12
    jmp .row_loop
    
.row_loop_done:
    # Restore callee-saved registers
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
