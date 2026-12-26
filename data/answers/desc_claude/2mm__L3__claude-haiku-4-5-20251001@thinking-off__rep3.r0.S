.globl mm2

mm2:
    # Arguments (System V AMD64 ABI):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # r8 = alpha (in xmm0)
    # r9 = beta (in xmm1)
    # stack+8 = tmp
    # stack+16 = A
    # stack+24 = B
    # stack+32 = C
    # stack+40 = D
    
    push rbp
    mov rbp, rsp
    sub rsp, 64
    
    # Save registers
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Load arguments from stack
    mov r10, [rbp + 16]    # tmp
    mov r11, [rbp + 24]    # A
    mov r12, [rbp + 32]    # B
    mov r13, [rbp + 40]    # C
    mov r14, [rbp + 48]    # D
    
    # Save alpha and beta
    movsd [rsp], xmm0      # alpha
    movsd [rsp + 8], xmm1  # beta
    
    # First phase: tmp = alpha * A * B
    # tmp is ni x nj matrix
    
    xor r15, r15           # i = 0
.loop_i:
    cmp r15, rdi
    jge .done_ab
    
    xor r8, r8             # j = 0
.loop_j:
    cmp r8, rsi
    jge .next_i
    
    # Compute tmp[i*nj + j] = alpha * (A[i,0]*B[0,j] + A[i,1]*B[1,j] + ... + A[i,nk-1]*B[nk-1,j])
    movsd xmm0, [rsp]      # alpha
    xorpd xmm2, xmm2      # sum = 0.0
    
    xor r9, r9             # k = 0
.loop_k:
    cmp r9, rdx
    jge .end_k
    
    # A[i*nk + k]
    mov rax, r15
    imul rax, rdx
    add rax, r9
    movsd xmm3, [r11 + rax*8]
    
    # B[k*nj + j]
    mov rax, r9
    imul rax, rsi
    add rax, r8
    movsd xmm4, [r12 + rax*8]
    
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r9
    jmp .loop_k
    
.end_k:
    # tmp[i*nj + j] = alpha * sum
    mulsd xmm2, xmm0
    mov rax, r15
    imul rax, rsi
    add rax, r8
    movsd [r10 + rax*8], xmm2
    
    inc r8
    jmp .loop_j
    
.next_i:
    inc r15
    jmp .loop_i
    
.done_ab:
    # Second phase: D = beta * D + tmp * C
    # D is ni x nl matrix
    
    xor r15, r15           # i = 0
.loop_i2:
    cmp r15, rdi
    jge .done_all
    
    xor r8, r8             # l = 0
.loop_l:
    cmp r8, rcx
    jge .next_i2
    
    # D[i*nl + l] = beta * D[i*nl + l] + (tmp[i,0]*C[0,l] + tmp[i,1]*C[1,l] + ... + tmp[i,nj-1]*C[nj-1,l])
    
    # Load current D[i*nl + l]
    mov rax, r15
    imul rax, rcx
    add rax, r8
    movsd xmm0, [r14 + rax*8]
    
    # Scale by beta
    movsd xmm1, [rsp + 8]
    mulsd xmm0, xmm1
    
    # Compute tmp * C part
    xorpd xmm2, xmm2      # sum = 0.0
    
    xor r9, r9             # j = 0
.loop_j2:
    cmp r9, rsi
    jge .end_j2
    
    # tmp[i*nj + j]
    mov rax, r15
    imul rax, rsi
    add rax, r9
    movsd xmm3, [r10 + rax*8]
    
    # C[j*nl + l]
    mov rax, r9
    imul rax, rcx
    add rax, r8
    movsd xmm4, [r13 + rax*8]
    
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r9
    jmp .loop_j2
    
.end_j2:
    # D[i*nl + l] = beta*D[i*nl + l] + sum
    addsd xmm0, xmm2
    mov rax, r15
    imul rax, rcx
    add rax, r8
    movsd [r14 + rax*8], xmm0
    
    inc r8
    jmp .loop_l
    
.next_i2:
    inc r15
    jmp .loop_i2
    
.done_all:
    # Restore registers
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    
    mov rsp, rbp
    pop rbp
    ret
