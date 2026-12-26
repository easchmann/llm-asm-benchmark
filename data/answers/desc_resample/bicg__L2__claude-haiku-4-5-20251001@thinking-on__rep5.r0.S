.globl bicg
.text

bicg:
    # Arguments (System V AMD64 ABI):
    # rdi = m (long)
    # rsi = n (long)
    # rdx = A (const double *)
    # rcx = s (double *)
    # r8 = q (double *)
    # r9 = p (const double *)
    # [rsp+8] = r (const double *)
    #
    # Computes: s = A^T * r  and  q = A * p
    # A is stored row-major: A[i*m + j] is element (i,j)
    
    push r12
    mov r12, [rsp + 16]   # Load r pointer from stack
    
    # ========== Phase 1: Compute q = A * p ==========
    # For each row i of A, compute dot product with p
    
    xor r10, r10          # i = 0
q_i_loop:
    cmp r10, rsi
    jge s_j_loop
    
    xorpd xmm0, xmm0     # q_acc = 0.0
    
    xor r11, r11          # j = 0
q_j_loop:
    cmp r11, rdi
    jge q_i_next
    
    # Compute linear index: i*m + j
    mov rax, r10
    imul rax, rdi
    add rax, r11
    
    # Load A[i*m+j] and p[j], multiply and accumulate
    movsd xmm1, [rdx + rax*8]  # xmm1 = A[i*m+j]
    movsd xmm2, [r9 + r11*8]   # xmm2 = p[j]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r11
    jmp q_j_loop
    
q_i_next:
    movsd [r8 + r10*8], xmm0   # Store q[i]
    inc r10
    jmp q_i_loop
    
    # ========== Phase 2: Compute s = A^T * r ==========
    # For each column j of A, compute dot product with r
    
s_j_loop:
    xor r10, r10          # j = 0
s_j_main:
    cmp r10, rdi
    jge end
    
    xorpd xmm0, xmm0     # s_acc = 0.0
    
    xor r11, r11          # i = 0
s_i_loop:
    cmp r11, rsi
    jge s_j_next
    
    # Compute linear index: i*m + j
    mov rax, r11
    imul rax, rdi
    add rax, r10
    
    # Load A[i*m+j] and r[i], multiply and accumulate
    movsd xmm1, [rdx + rax*8]  # xmm1 = A[i*m+j]
    movsd xmm2, [r12 + r11*8]  # xmm2 = r[i]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r11
    jmp s_i_loop
    
s_j_next:
    movsd [rcx + r10*8], xmm0   # Store s[j]
    inc r10
    jmp s_j_main
    
end:
    pop r12
    ret
