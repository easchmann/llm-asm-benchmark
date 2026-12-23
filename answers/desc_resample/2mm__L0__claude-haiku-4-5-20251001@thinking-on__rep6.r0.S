.globl mm2
mm2:
    # Arguments:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # xmm0 = alpha
    # xmm1 = beta
    # [rsp+8] = tmp
    # [rsp+16] = A
    # [rsp+24] = B
    # [rsp+32] = C
    # [rsp+40] = D
    
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Load pointers from stack
    mov r8, [rsp + 48]      # tmp
    mov r9, [rsp + 56]      # A
    mov r10, [rsp + 64]     # B
    mov r11, [rsp + 72]     # C
    mov r12, [rsp + 80]     # D
    
    # Save alpha and beta
    movsd xmm2, xmm0        # alpha in xmm2
    movsd xmm3, xmm1        # beta in xmm3
    
    # First loop: tmp[i*nj + j] = sum(alpha * A[i*nk + k] * B[k*nj + j] for k in nk)
    xor r13, r13            # i = 0
    
loop_i1:
    cmp r13, rdi            # i < ni
    jge end_loop_i1
    
    xor r14, r14            # j = 0
    
loop_j1:
    cmp r14, rsi            # j < nj
    jge end_loop_j1
    
    # tmp[i*nj + j] = 0
    xorpd xmm4, xmm4        # accumulator = 0
    xor r15, r15            # k = 0
    
loop_k1:
    cmp r15, rdx            # k < nk
    jge end_loop_k1
    
    # A[i*nk + k]
    mov rax, r13
    imul rax, rdx           # i * nk
    add rax, r15            # i * nk + k
    movsd xmm5, [r9 + rax*8]
    
    # B[k*nj + j]
    mov rax, r15
    imul rax, rsi           # k * nj
    add rax, r14            # k * nj + j
    movsd xmm6, [r10 + rax*8]
    
    # tmp_val += alpha * A[i*nk + k] * B[k*nj + j]
    movsd xmm7, xmm5
    mulsd xmm7, xmm6        # A[i*nk + k] * B[k*nj + j]
    mulsd xmm7, xmm2        # alpha * (A * B)
    addsd xmm4, xmm7
    
    inc r15
    jmp loop_k1
    
end_loop_k1:
    # tmp[i*nj + j] = accumulator
    mov rax, r13
    imul rax, rsi           # i * nj
    add rax, r14            # i * nj + j
    movsd [r8 + rax*8], xmm4
    
    inc r14
    jmp loop_j1
    
end_loop_j1:
    inc r13
    jmp loop_i1
    
end_loop_i1:
    # Second loop: D[i*nl + j] = beta * D[i*nl + j] + sum(tmp[i*nj + k] * C[k*nl + j] for k in nj)
    xor r13, r13            # i = 0
    
loop_i2:
    cmp r13, rdi            # i < ni
    jge end_loop_i2
    
    xor r14, r14            # j = 0
    
loop_j2:
    cmp r14, rcx            # j < nl
    jge end_loop_j2
    
    # D[i*nl + j] = D[i*nl + j] * beta + ...
    mov rax, r13
    imul rax, rcx           # i * nl
    add rax, r14            # i * nl + j
    movsd xmm4, [r12 + rax*8]
    mulsd xmm4, xmm3        # D * beta
    
    # Add sum(tmp[i*nj + k] * C[k*nl + j] for k in nj)
    xor r15, r15            # k = 0
    
loop_k2:
    cmp r15, rsi            # k < nj
    jge end_loop_k2
    
    # tmp[i*nj + k]
    mov rbx, r13
    imul rbx, rsi           # i * nj
    add rbx, r15            # i * nj + k
    movsd xmm5, [r8 + rbx*8]
    
    # C[k*nl + j]
    mov rbx, r15
    imul rbx, rcx           # k * nl
    add rbx, r14            # k * nl + j
    movsd xmm6, [r11 + rbx*8]
    
    # D_val += tmp[i*nj + k] * C[k*nl + j]
    movsd xmm7, xmm5
    mulsd xmm7, xmm6
    addsd xmm4, xmm7
    
    inc r15
    jmp loop_k2
    
end_loop_k2:
    # Store updated D[i*nl + j]
    mov rax, r13
    imul rax, rcx           # i * nl
    add rax, r14            # i * nl + j
    movsd [r12 + rax*8], xmm4
    
    inc r14
    jmp loop_j2
    
end_loop_j2:
    inc r13
    jmp loop_i2
    
end_loop_i2:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
