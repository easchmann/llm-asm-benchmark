.section .text
.globl bicg
.type bicg, @function
bicg:
    # Arguments (System V AMD64 ABI):
    # rdi = m (long)
    # rsi = n (long)
    # rdx = A (const double *)
    # rcx = s (double *)
    # r8 = q (double *)
    # r9 = p (const double *)
    # [rsp + 8] = r (const double *)
    
    # Load r pointer from stack
    mov r10, [rsp + 8]
    
    # ============================================================
    # Compute s = A^T * r
    # For each j from 0 to m-1:
    #   s[j] = sum over i of A[i*m + j] * r[i]
    # ============================================================
    xor r11, r11        # j counter
    
.loop_s_j:
    cmp r11, rdi        # j < m?
    jge .start_q
    
    xorpd xmm0, xmm0    # accumulator = 0.0
    xor r12, r12        # i counter
    
.loop_s_i:
    cmp r12, rsi        # i < n?
    jge .store_s
    
    # Calculate linear index: i*m + j
    mov rax, r12
    imul rax, rdi
    add rax, r11
    
    # Load A[i*m + j] and r[i], multiply, add to accumulator
    movsd xmm1, [rdx + rax*8]       # A[i*m + j]
    mulsd xmm1, [r10 + r12*8]       # multiply by r[i]
    addsd xmm0, xmm1                # add to accumulator
    
    inc r12
    jmp .loop_s_i
    
.store_s:
    # Store result in s[j]
    movsd [rcx + r11*8], xmm0
    
    inc r11
    jmp .loop_s_j
    
    # ============================================================
    # Compute q = A * p
    # For each i from 0 to n-1:
    #   q[i] = sum over j of A[i*m + j] * p[j]
    # ============================================================
.start_q:
    xor r11, r11        # i counter
    
.loop_q_i:
    cmp r11, rsi        # i < n?
    jge .done
    
    xorpd xmm0, xmm0    # accumulator = 0.0
    xor r12, r12        # j counter
    
.loop_q_j:
    cmp r12, rdi        # j < m?
    jge .store_q
    
    # Calculate linear index: i*m + j
    mov rax, r11
    imul rax, rdi
    add rax, r12
    
    # Load A[i*m + j] and p[j], multiply, add to accumulator
    movsd xmm1, [rdx + rax*8]       # A[i*m + j]
    mulsd xmm1, [r9 + r12*8]        # multiply by p[j]
    addsd xmm0, xmm1                # add to accumulator
    
    inc r12
    jmp .loop_q_j
    
.store_q:
    # Store result in q[i]
    movsd [r8 + r11*8], xmm0
    
    inc r11
    jmp .loop_q_i
    
.done:
    ret
