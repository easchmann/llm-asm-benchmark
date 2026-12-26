.text
.globl gesummv
gesummv:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    
    # Phase 1: compute tmp = A * x
    xor rax, rax                # i = 0
    
.phase1_i:
    cmp rax, rdi
    jge .phase1_end
    
    xorpd xmm2, xmm2            # sum = 0
    xor r10, r10                # j = 0
    
.phase1_j:
    cmp r10, rdi
    jge .phase1_j_end
    
    mov r11, rax
    imul r11, rdi               # r11 = i * n
    add r11, r10                # r11 = i * n + j
    
    movsd xmm3, [rsi + r11*8]   # xmm3 = A[i,j]
    mulsd xmm3, [r8 + r10*8]    # xmm3 *= x[j]
    addsd xmm2, xmm3            # sum += A[i,j] * x[j]
    
    inc r10
    jmp .phase1_j
    
.phase1_j_end:
    movsd [rcx + rax*8], xmm2   # tmp[i] = sum
    inc rax
    jmp .phase1_i
    
.phase1_end:
    # Phase 2: compute y = alpha * tmp + beta * (B * x)
    xor rax, rax                # i = 0
    
.phase2_i:
    cmp rax, rdi
    jge .done
    
    xorpd xmm2, xmm2            # sum_b = 0
    xor r10, r10                # j = 0
    
.phase2_j:
    cmp r10, rdi
    jge .phase2_j_end
    
    mov r11, rax
    imul r11, rdi               # r11 = i * n
    add r11, r10                # r11 = i * n + j
    
    movsd xmm3, [rdx + r11*8]   # xmm3 = B[i,j]
    mulsd xmm3, [r8 + r10*8]    # xmm3 *= x[j]
    addsd xmm2, xmm3            # sum_b += B[i,j] * x[j]
    
    inc r10
    jmp .phase2_j
    
.phase2_j_end:
    movsd xmm3, [rcx + rax*8]   # xmm3 = tmp[i]
    mulsd xmm3, xmm0            # xmm3 = alpha * tmp[i]
    mulsd xmm2, xmm1            # xmm2 = beta * sum_b
    addsd xmm3, xmm2            # xmm3 = alpha*tmp[i] + beta*sum_b
    movsd [r9 + rax*8], xmm3    # y[i] = result
    
    inc rax
    jmp .phase2_i
    
.done:
    ret
