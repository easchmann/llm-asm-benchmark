.globl mm2
mm2:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32
    
    # Load pointers from stack arguments
    # Arguments: rdi=ni, rsi=nj, rdx=nk, rcx=nl
    #            xmm0=alpha, xmm1=beta
    #            r8=tmp, r9=A
    #            [rbp+16]=B, [rbp+24]=C, [rbp+32]=D
    mov r10, [rbp + 16]  # B
    mov r11, [rbp + 24]  # C
    mov r12, [rbp + 32]  # D
    
    # Save alpha and beta in non-volatile registers
    movsd xmm14, xmm0    # alpha
    movsd xmm15, xmm1    # beta
    
    # Step 1: Compute tmp = alpha * A * B (ni x nj matrix)
    # For each i in [0, ni):
    #   For each j in [0, nj):
    #     tmp[i*nj + j] = alpha * sum(A[i*nk + k] * B[k*nj + j] for k in [0, nk))
    
    xor r13, r13  # i = 0
.loop_i1:
    cmp r13, rdi
    jge .step2_start
    
    xor r14, r14  # j = 0
.loop_j1:
    cmp r14, rsi
    jge .loop_i1_next
    
    pxor xmm2, xmm2  # accumulator = 0
    xor r15, r15     # k = 0
.loop_k1:
    cmp r15, rdx
    jge .k1_done
    
    # Load A[i*nk + k]
    mov rax, r13
    imul rax, rdx
    add rax, r15
    movsd xmm3, [r9 + rax*8]
    
    # Load B[k*nj + j]
    mov rax, r15
    imul rax, rsi
    add rax, r14
    movsd xmm4, [r10 + rax*8]
    
    # Multiply and accumulate
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r15
    jmp .loop_k1
    
.k1_done:
    # tmp[i*nj + j] = alpha * accumulator
    mulsd xmm2, xmm14
    mov rax, r13
    imul rax, rsi
    add rax, r14
    movsd [r8 + rax*8], xmm2
    
    inc r14
    jmp .loop_j1
    
.loop_i1_next:
    inc r13
    jmp .loop_i1
    
.step2_start:
    # Step 2: Compute D = tmp * C + beta * D (ni x nl matrix)
    # For each i in [0, ni):
    #   For each l in [0, nl):
    #     D[i*nl + l] = beta * D[i*nl + l] + sum(tmp[i*nj + j] * C[j*nl + l] for j in [0, nj))
    
    xor r13, r13  # i = 0
.loop_i2:
    cmp r13, rdi
    jge .done
    
    xor r15, r15  # l = 0
.loop_l:
    cmp r15, rcx
    jge .loop_i2_next
    
    pxor xmm2, xmm2  # accumulator = 0
    xor r14, r14     # j = 0
.loop_j2:
    cmp r14, rsi
    jge .j2_done
    
    # Load tmp[i*nj + j]
    mov rax, r13
    imul rax, rsi
    add rax, r14
    movsd xmm3, [r8 + rax*8]
    
    # Load C[j*nl + l]
    mov rax, r14
    imul rax, rcx
    add rax, r15
    movsd xmm4, [r11 + rax*8]
    
    # Multiply and accumulate
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r14
    jmp .loop_j2
    
.j2_done:
    # Load D[i*nl + l]
    mov rax, r13
    imul rax, rcx
    add rax, r15
    movsd xmm3, [r12 + rax*8]
    
    # D[i*nl + l] = beta * D[i*nl + l] + accumulator
    mulsd xmm3, xmm15
    addsd xmm2, xmm3
    
    # Store result back to D[i*nl + l]
    movsd [r12 + rax*8], xmm2
    
    inc r15
    jmp .loop_l
    
.loop_i2_next:
    inc r13
    jmp .loop_i2
    
.done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
