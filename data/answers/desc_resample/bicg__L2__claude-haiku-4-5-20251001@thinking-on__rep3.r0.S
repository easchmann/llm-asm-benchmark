.globl bicg
bicg:
    push rbp
    push r12
    mov rbp, rsp
    
    # Arguments (System V AMD64):
    # rdi = m
    # rsi = n
    # rdx = A (pointer)
    # rcx = s (pointer)
    # r8  = q (pointer)
    # r9  = p (pointer)
    # [rbp + 16] = r (pointer) - 7th argument on stack
    
    # Compute q = A * p
    # For each row i: q[i] = sum(A[i*m + j] * p[j] for j=0..m-1)
    
    xor r10, r10            # i = 0
    
.L_q_loop_i:
    cmp r10, rsi            # if i >= n, done
    jge .L_q_done
    
    xorpd xmm0, xmm0       # sum = 0.0
    xor r11, r11            # j = 0
    
.L_q_loop_j:
    cmp r11, rdi            # if j >= m, done with row
    jge .L_q_loop_j_done
    
    # Calculate index: A[i*m + j]
    mov rax, r10            # rax = i
    imul rax, rdi           # rax = i * m
    add rax, r11            # rax = i*m + j
    
    # Load A[i*m + j] and p[j], multiply and accumulate
    movsd xmm1, [rdx + rax*8]       # xmm1 = A[i*m + j]
    mulsd xmm1, [r9 + r11*8]        # xmm1 *= p[j]
    addsd xmm0, xmm1                # xmm0 += xmm1
    
    inc r11
    jmp .L_q_loop_j
    
.L_q_loop_j_done:
    # Store q[i]
    movsd [r8 + r10*8], xmm0
    
    inc r10
    jmp .L_q_loop_i
    
.L_q_done:
    
    # Compute s = A^T * r
    # For each column j: s[j] = sum(A[i*m + j] * r[i] for i=0..n-1)
    
    xor r10, r10            # j = 0
    
.L_s_loop_j:
    cmp r10, rdi            # if j >= m, done
    jge .L_s_done
    
    xorpd xmm0, xmm0       # sum = 0.0
    xor r11, r11            # i = 0
    
    mov r12, [rbp + 16]    # Load pointer to r
    
.L_s_loop_i:
    cmp r11, rsi            # if i >= n, done with column
    jge .L_s_loop_i_done
    
    # Calculate index: A[i*m + j]
    mov rax, r11            # rax = i
    imul rax, rdi           # rax = i * m
    add rax, r10            # rax = i*m + j
    
    # Load A[i*m + j] and r[i], multiply and accumulate
    movsd xmm1, [rdx + rax*8]       # xmm1 = A[i*m + j]
    mulsd xmm1, [r12 + r11*8]       # xmm1 *= r[i]
    addsd xmm0, xmm1                # xmm0 += xmm1
    
    inc r11
    jmp .L_s_loop_i
    
.L_s_loop_i_done:
    # Store s[j]
    movsd [rcx + r10*8], xmm0
    
    inc r10
    jmp .L_s_loop_j
    
.L_s_done:
    
    pop r12
    pop rbp
    ret
