.globl bicg
bicg:
    # Arguments (System V AMD64 ABI):
    # rdi = m (number of columns in A, number of elements in s and p)
    # rsi = n (number of rows in A, number of elements in q and r)
    # rdx = A (pointer to n x m matrix, row-major)
    # rcx = s (pointer to output vector of m elements)
    # r8 = q (pointer to output vector of n elements)
    # r9 = p (pointer to input vector of m elements)
    # [rsp + 8] = r (pointer to input vector of n elements)
    
    push rbp
    mov rbp, rsp
    push r12
    
    # Save the r pointer (7th argument from stack)
    mov r12, [rbp + 16]
    
    # ===== Compute q = A * p =====
    # For each row i: q[i] = sum_j A[i*m + j] * p[j]
    
    xor r10, r10              # r10 = i (outer loop counter)
    
.loop_q:
    cmp r10, rsi              # if i >= n, done with q computation
    jge .done_q
    
    xorpd xmm0, xmm0         # xmm0 = sum = 0.0
    xor r11, r11              # r11 = j (inner loop counter)
    
.inner_q:
    cmp r11, rdi              # if j >= m, done with this row
    jge .store_q
    
    # Calculate byte offset: (i*m + j) * 8
    mov rax, r10              # rax = i
    imul rax, rdi             # rax = i * m
    add rax, r11              # rax = i*m + j
    shl rax, 3                # rax = (i*m + j) * 8 (convert to byte offset)
    
    # Load A[i*m + j] and p[j], multiply and accumulate
    movsd xmm1, [rdx + rax]   # xmm1 = A[i*m + j]
    movsd xmm2, [r9 + r11*8]  # xmm2 = p[j]
    
    mulsd xmm1, xmm2          # xmm1 = A[i*m + j] * p[j]
    addsd xmm0, xmm1          # xmm0 += xmm1
    
    inc r11
    jmp .inner_q
    
.store_q:
    # Store q[i]
    mov rax, r10
    shl rax, 3
    movsd [r8 + rax], xmm0
    
    inc r10
    jmp .loop_q
    
.done_q:
    # ===== Compute s = A^T * r =====
    # For each column j: s[j] = sum_i A[i*m + j] * r[i]
    
    xor r10, r10              # r10 = j (outer loop counter)
    
.loop_s:
    cmp r10, rdi              # if j >= m, done with s computation
    jge .done_s
    
    xorpd xmm0, xmm0         # xmm0 = sum = 0.0
    xor r11, r11              # r11 = i (inner loop counter)
    
.inner_s:
    cmp r11, rsi              # if i >= n, done with this column
    jge .store_s
    
    # Calculate byte offset: (i*m + j) * 8
    mov rax, r11              # rax = i
    imul rax, rdi             # rax = i * m
    add rax, r10              # rax = i*m + j
    shl rax, 3                # rax = (i*m + j) * 8 (convert to byte offset)
    
    # Load A[i*m + j] and r[i], multiply and accumulate
    movsd xmm1, [rdx + rax]   # xmm1 = A[i*m + j]
    movsd xmm2, [r12 + r11*8] # xmm2 = r[i]
    
    mulsd xmm1, xmm2          # xmm1 = A[i*m + j] * r[i]
    addsd xmm0, xmm1          # xmm0 += xmm1
    
    inc r11
    jmp .inner_s
    
.store_s:
    # Store s[j]
    mov rax, r10
    shl rax, 3
    movsd [rcx + rax], xmm0
    
    inc r10
    jmp .loop_s
    
.done_s:
    pop r12
    pop rbp
    ret
