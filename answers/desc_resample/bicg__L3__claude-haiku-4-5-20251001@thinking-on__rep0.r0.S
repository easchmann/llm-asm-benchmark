.globl bicg
bicg:
    # Arguments:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # [rbp+16] = r (after push rbp)
    
    push rbp
    mov rbp, rsp
    push rbx
    
    # Get pointer to r from stack
    mov r10, [rbp + 16]
    
    # Compute s = A^T * r
    # s[i] = sum(A[j*m + i] * r[j]) for j = 0 to n-1
    
    xor rax, rax                # i = 0
s_i_loop:
    cmp rax, rdi                # i < m?
    jge s_i_loop_done
    
    xorpd xmm0, xmm0            # accumulator = 0.0
    xor rbx, rbx                # j = 0
s_j_loop:
    cmp rbx, rsi                # j < n?
    jge s_j_loop_done
    
    # Calculate index: j*m + i
    mov r11, rbx
    imul r11, rdi               # r11 = j*m
    add r11, rax                # r11 = j*m + i
    
    movsd xmm1, [rdx + r11*8]   # xmm1 = A[j*m + i]
    movsd xmm2, [r10 + rbx*8]   # xmm2 = r[j]
    mulsd xmm1, xmm2            # xmm1 *= xmm2
    addsd xmm0, xmm1            # accumulator += xmm1
    
    add rbx, 1
    jmp s_j_loop
s_j_loop_done:
    
    movsd [rcx + rax*8], xmm0   # s[i] = accumulator
    add rax, 1
    jmp s_i_loop
s_i_loop_done:
    
    # Compute q = A * p
    # q[i] = sum(A[i*m + j] * p[j]) for j = 0 to m-1
    
    xor rax, rax                # i = 0
q_i_loop:
    cmp rax, rsi                # i < n?
    jge q_i_loop_done
    
    xorpd xmm0, xmm0            # accumulator = 0.0
    xor rbx, rbx                # j = 0
q_j_loop:
    cmp rbx, rdi                # j < m?
    jge q_j_loop_done
    
    # Calculate index: i*m + j
    mov r11, rax
    imul r11, rdi               # r11 = i*m
    add r11, rbx                # r11 = i*m + j
    
    movsd xmm1, [rdx + r11*8]   # xmm1 = A[i*m + j]
    movsd xmm2, [r9 + rbx*8]    # xmm2 = p[j]
    mulsd xmm1, xmm2            # xmm1 *= xmm2
    addsd xmm0, xmm1            # accumulator += xmm1
    
    add rbx, 1
    jmp q_j_loop
q_j_loop_done:
    
    movsd [r8 + rax*8], xmm0    # q[i] = accumulator
    add rax, 1
    jmp q_i_loop
q_i_loop_done:
    
    pop rbx
    pop rbp
    ret
