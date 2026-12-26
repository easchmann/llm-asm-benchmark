.globl mm2
mm2:
    push rbp
    mov rbp, rsp
    
    push r12
    push r13
    push r14
    push r15
    
    # Arguments:
    # rdi: ni
    # rsi: nj
    # rdx: nk
    # rcx: nl
    # xmm0: alpha
    # xmm1: beta
    # r8: tmp
    # r9: A
    # 16(%rbp): B
    # 24(%rbp): C
    # 32(%rbp): D
    
    mov r10, 16(%rbp)  # B
    mov r11, 24(%rbp)  # C
    mov r12, 32(%rbp)  # D
    
    # First part: tmp[i][j] = alpha * sum_k(A[i][k] * B[k][j])
    
    xor r13, r13       # i = 0
    
.L1:
    cmp r13, rdi       # if (i >= ni) exit loop
    jge .L2
    
    xor r14, r14       # j = 0
    
.L1_j:
    cmp r14, rsi       # if (j >= nj) exit inner loop
    jge .L1_i_next
    
    # Compute sum_k(A[i][k] * B[k][j])
    xorpd %xmm2, %xmm2 # sum = 0.0
    xor r15, r15       # k = 0
    
.L1_k:
    cmp r15, rdx       # if (k >= nk) exit k loop
    jge .L1_k_done
    
    # Compute index for A[i][k]: (i * nk + k)
    mov rax, r13
    imul rax, rdx
    add rax, r15
    
    # Load A[i][k]
    movsd (r9, rax, 8), %xmm3
    
    # Compute index for B[k][j]: (k * nj + j)
    mov rax, r15
    imul rax, rsi
    add rax, r14
    
    # Load B[k][j]
    movsd (r10, rax, 8), %xmm4
    
    # sum += A[i][k] * B[k][j]
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    
    inc r15
    jmp .L1_k
    
.L1_k_done:
    # tmp[i][j] = alpha * sum
    mulsd %xmm0, %xmm2
    
    # Compute index for tmp[i][j]: (i * nj + j)
    mov rax, r13
    imul rax, rsi
    add rax, r14
    
    # Store tmp[i][j]
    movsd %xmm2, (r8, rax, 8)
    
    inc r14
    jmp .L1_j
    
.L1_i_next:
    inc r13
    jmp .L1
    
.L2:
    # Second part: D[i][j] = beta * D[i][j] + sum_k(tmp[i][k] * C[k][j])
    
    xor r13, r13       # i = 0
    
.L3:
    cmp r13, rdi       # if (i >= ni) exit loop
    jge .L4
    
    xor r14, r14       # j = 0
    
.L3_j:
    cmp r14, rcx       # if (j >= nl) exit inner loop
    jge .L3_i_next
    
    # Load D[i][j]
    mov rax, r13
    imul rax, rcx
    add rax, r14
    movsd (r12, rax, 8), %xmm2
    
    # Compute beta * D[i][j]
    mulsd %xmm1, %xmm2
    
    # Compute sum_k(tmp[i][k] * C[k][j])
    xorpd %xmm3, %xmm3 # sum = 0.0
    xor r15, r15       # k = 0
    
.L3_k:
    cmp r15, rsi       # if (k >= nj) exit k loop
    jge .L3_k_done
    
    # Compute index for tmp[i][k]: (i * nj + k)
    mov rax, r13
    imul rax, rsi
    add rax, r15
    
    # Load tmp[i][k]
    movsd (r8, rax, 8), %xmm4
    
    # Compute index for C[k][j]: (k * nl + j)
    mov rax, r15
    imul rax, rcx
    add rax, r14
    
    # Load C[k][j]
    movsd (r11, rax, 8), %xmm5
    
    # sum += tmp[i][k] * C[k][j]
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    
    inc r15
    jmp .L3_k
    
.L3_k_done:
    # D[i][j] = beta * D[i][j] + sum
    addsd %xmm3, %xmm2
    
    # Compute index for D[i][j]: (i * nl + j)
    mov rax, r13
    imul rax, rcx
    add rax, r14
    
    # Store D[i][j]
    movsd %xmm2, (r12, rax, 8)
    
    inc r14
    jmp .L3_j
    
.L3_i_next:
    inc r13
    jmp .L3
    
.L4:
    # Restore registers
    pop r15
    pop r14
    pop r13
    pop r12
    
    pop rbp
    ret
