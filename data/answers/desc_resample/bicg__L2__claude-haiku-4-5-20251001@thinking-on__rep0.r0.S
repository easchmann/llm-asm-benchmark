.section .text
.globl bicg

bicg:
    # Arguments: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, rsp+8=r
    # Compute q = A * p and s = A^T * r
    
    mov r12, [rsp + 8]  # Load r pointer from stack (7th argument)
    
    # === Compute q = A * p ===
    # For each row i: q[i] = sum(A[i*m + j] * p[j] for j in 0..m-1)
    xor r10, r10        # i = 0 (row counter)
    
.L_q_row:
    cmp r10, rsi        # i < n?
    jge .L_q_end
    
    vxorpd ymm0, ymm0, ymm0  # sum = 0 (accumulator)
    
    # Compute base offset for row i: i*m
    mov rax, r10
    imul rax, rdi       # rax = i*m
    
    xor r11, r11        # j = 0 (column counter)
    
.L_q_col_vec:
    # Process 4 elements at once using AVX2
    lea r13, [r11 + 4]
    cmp r13, rdi        # j+4 <= m?
    jg .L_q_col_rem
    
    # Load p[j..j+3]
    vmovupd ymm1, [r9 + r11*8]
    
    # Load A[i*m+j..i*m+j+3]
    mov r13, rax
    add r13, r11        # r13 = i*m+j
    vmovupd ymm2, [rdx + r13*8]
    
    # Multiply and accumulate
    vmulpd ymm1, ymm1, ymm2
    vaddpd ymm0, ymm0, ymm1
    
    add r11, 4
    jmp .L_q_col_vec
    
.L_q_col_rem:
    # Process remaining elements (less than 4)
    cmp r11, rdi        # j < m?
    jge .L_q_col_end
    
    mov r13, rax
    add r13, r11        # r13 = i*m+j
    
    movsd xmm1, [r9 + r11*8]    # p[j]
    movsd xmm2, [rdx + r13*8]   # A[i*m+j]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r11
    jmp .L_q_col_rem
    
.L_q_col_end:
    # Horizontal sum of 4 doubles in ymm0
    vextractf128 xmm1, ymm0, 1
    vaddpd xmm0, xmm0, xmm1
    vhaddpd xmm0, xmm0, xmm0
    
    # Store q[i]
    vmovsd [r8 + r10*8], xmm0
    
    inc r10
    jmp .L_q_row
    
.L_q_end:
    
    # === Compute s = A^T * r ===
    # For each column j: s[j] = sum(A[i*m + j] * r[i] for i in 0..n-1)
    xor r10, r10        # j = 0 (column counter)
    
.L_s_col:
    cmp r10, rdi        # j < m?
    jge .L_s_end
    
    xorpd xmm0, xmm0    # sum = 0
    
    xor r11, r11        # i = 0 (row counter)
    
.L_s_row:
    cmp r11, rsi        # i < n?
    jge .L_s_row_end
    
    # Compute index i*m+j
    mov r13, r11
    imul r13, rdi       # r13 = i*m
    add r13, r10        # r13 = i*m+j
    
    # Load A[i*m+j] and r[i]
    movsd xmm1, [rdx + r13*8]
    movsd xmm2, [r12 + r11*8]
    
    # Multiply and accumulate
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r11
    jmp .L_s_row
    
.L_s_row_end:
    # Store s[j]
    movsd [rcx + r10*8], xmm0
    
    inc r10
    jmp .L_s_col
    
.L_s_end:
    
    vzeroupper          # Clear upper bits of YMM registers
    ret
