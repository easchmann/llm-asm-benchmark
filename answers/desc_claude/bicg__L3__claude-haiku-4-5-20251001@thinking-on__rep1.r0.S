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
    
    push r12
    
    # Load the 7th argument (r pointer) from stack
    mov r12, [rsp + 16]
    
    # Compute q = A * p
    # For each row i of A: q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
    
    xor r10, r10        # i = 0 (row counter)
    
.loop_q:
    cmp r10, rsi        # if i >= n, done with q
    jge .q_done
    
    # rax points to A[i*m] (start of row i)
    mov rax, r10
    imul rax, rdi       # rax = i * m
    lea rax, [rdx + rax*8]  # rax = &A[i*m]
    
    xorpd xmm0, xmm0    # q[i] accumulator = 0
    xor r11, r11        # j = 0 (column counter)
    
.inner_loop_q:
    cmp r11, rdi        # if j >= m, done with this row
    jge .q_row_done
    
    # Load A[i*m + j] and p[j], multiply and accumulate
    movsd xmm1, [rax + r11*8]   # xmm1 = A[i*m + j]
    movsd xmm2, [r9 + r11*8]    # xmm2 = p[j]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r11
    jmp .inner_loop_q
    
.q_row_done:
    movsd [r8 + r10*8], xmm0    # Store q[i]
    inc r10
    jmp .loop_q
    
.q_done:
    # Compute s = A^T * r
    # For each column j of A: s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
    
    xor r10, r10        # j = 0 (column counter)
    
.loop_s:
    cmp r10, rdi        # if j >= m, done with s
    jge .s_done
    
    xorpd xmm0, xmm0    # s[j] accumulator = 0
    xor r11, r11        # i = 0 (row counter)
    
.inner_loop_s:
    cmp r11, rsi        # if i >= n, done with this column
    jge .s_col_done
    
    # Compute A[i*m + j] address and load A[i*m + j] and r[i], multiply and accumulate
    mov rax, r11
    imul rax, rdi       # rax = i * m
    add rax, r10        # rax = i * m + j
    movsd xmm1, [rdx + rax*8]   # xmm1 = A[i*m + j]
    movsd xmm2, [r12 + r11*8]   # xmm2 = r[i]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r11
    jmp .inner_loop_s
    
.s_col_done:
    movsd [rcx + r10*8], xmm0    # Store s[j]
    inc r10
    jmp .loop_s
    
.s_done:
    pop r12
    ret
