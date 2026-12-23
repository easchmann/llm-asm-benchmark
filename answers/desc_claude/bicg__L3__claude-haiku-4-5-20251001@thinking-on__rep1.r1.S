.text
.globl bicg

bicg:
    # Arguments (System V calling convention):
    # rdi = m (number of columns in A)
    # rsi = n (number of rows in A)
    # rdx = A (pointer to matrix, stored row-major)
    # rcx = s (pointer to output, m elements)
    # r8 = q (pointer to output, n elements)
    # r9 = p (pointer to input, m elements)
    # [rsp + 8] = r (pointer to input, n elements)
    
    pushq %r12
    
    # Load the 7th argument (r pointer) from stack
    # After push, it's at [rsp + 16]
    movq 16(%rsp), %r12
    
    # Compute q = A * p
    # For each row i of A: q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
    
    xorq %r10, %r10        # i = 0 (row counter)
    
.loop_q:
    cmpq %rsi, %r10        # if i >= n, done with q
    jge .q_done
    
    # rax points to A[i*m] (start of row i)
    movq %r10, %rax
    imulq %rdi, %rax       # rax = i * m
    leaq (%rdx, %rax, 8), %rax  # rax = &A[i*m]
    
    xorpd %xmm0, %xmm0    # q[i] accumulator = 0
    xorq %r11, %r11        # j = 0 (column counter)
    
.inner_loop_q:
    cmpq %rdi, %r11        # if j >= m, done with this row
    jge .q_row_done
    
    # Load A[i*m + j] and p[j], multiply and accumulate
    movsd (%rax, %r11, 8), %xmm1   # xmm1 = A[i*m + j]
    movsd (%r9, %r11, 8), %xmm2    # xmm2 = p[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .inner_loop_q
    
.q_row_done:
    movsd %xmm0, (%r8, %r10, 8)    # Store q[i]
    incq %r10
    jmp .loop_q
    
.q_done:
    # Compute s = A^T * r
    # For each column j of A: s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
    
    xorq %r10, %r10        # j = 0 (column counter)
    
.loop_s:
    cmpq %rdi, %r10        # if j >= m, done with s
    jge .s_done
    
    xorpd %xmm0, %xmm0    # s[j] accumulator = 0
    xorq %r11, %r11        # i = 0 (row counter)
    
.inner_loop_s:
    cmpq %rsi, %r11        # if i >= n, done with this column
    jge .s_col_done
    
    # Compute A[i*m + j] address and load A[i*m + j] and r[i], multiply and accumulate
    movq %r11, %rax
    imulq %rdi, %rax       # rax = i * m
    addq %r10, %rax        # rax = i * m + j
    movsd (%rdx, %rax, 8), %xmm1   # xmm1 = A[i*m + j]
    movsd (%r12, %r11, 8), %xmm2   # xmm2 = r[i]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .inner_loop_s
    
.s_col_done:
    movsd %xmm0, (%rcx, %r10, 8)    # Store s[j]
    incq %r10
    jmp .loop_s
    
.s_done:
    popq %r12
    ret
