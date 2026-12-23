.globl mm2
mm2:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Arguments at function entry:
    # rdi: ni
    # rsi: nj
    # rdx: nk
    # rcx: nl
    # xmm0: alpha
    # xmm1: beta
    # r8: tmp
    # r9: A
    # [rbp+16]: B
    # [rbp+24]: C
    # [rbp+32]: D
    
    mov r10, [rbp+16]  # r10 = B
    mov r11, [rbp+24]  # r11 = C
    mov r12, [rbp+32]  # r12 = D
    
    # Step 1: Compute tmp = alpha * A * B
    # For i in [0, ni):
    #   For j in [0, nj):
    #     tmp[i*nj + j] = alpha * sum(A[i*nk + k] * B[k*nj + j] for k in [0, nk))
    
    xor r13, r13       # i = 0
.loop_i_1:
    cmp r13, rdi       # if i >= ni, done with step 1
    jge .start_step2
    
    xor r14, r14       # j = 0
.loop_j_1:
    cmp r14, rsi       # if j >= nj, next i
    jge .next_i_1
    
    xorpd xmm2, xmm2    # accumulator = 0
    xor r15, r15        # k = 0
.loop_k_1:
    cmp r15, rdx        # if k >= nk, done with sum
    jge .compute_tmp_ij
    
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
    
    # accumulator += A[i*nk + k] * B[k*nj + j]
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r15
    jmp .loop_k_1
    
.compute_tmp_ij:
    # tmp[i*nj + j] = alpha * accumulator
    mulsd xmm2, xmm0
    
    # Compute index: i*nj + j
    mov rax, r13
    imul rax, rsi
    add rax, r14
    
    # Store result
    movsd [r8 + rax*8], xmm2
    
    inc r14
    jmp .loop_j_1
    
.next_i_1:
    inc r13
    jmp .loop_i_1
    
.start_step2:
    # Step 2: Compute D = tmp * C + beta * D
    # For i in [0, ni):
    #   For l in [0, nl):
    #     D[i*nl + l] = sum(tmp[i*nj + j] * C[j*nl + l] for j in [0, nj)) + beta * D[i*nl + l]
    
    xor r13, r13       # i = 0
.loop_i_2:
    cmp r13, rdi       # if i >= ni, done
    jge .exit
    
    xor r14, r14       # l = 0
.loop_l_2:
    cmp r14, rcx       # if l >= nl, next i
    jge .next_i_2
    
    xorpd xmm2, xmm2    # accumulator = 0
    xor r15, r15        # j = 0
.loop_j_2:
    cmp r15, rsi        # if j >= nj, done with sum
    jge .compute_D_il
    
    # Load tmp[i*nj + j]
    mov rax, r13
    imul rax, rsi
    add rax, r15
    movsd xmm3, [r8 + rax*8]
    
    # Load C[j*nl + l]
    mov rax, r15
    imul rax, rcx
    add rax, r14
    movsd xmm4, [r11 + rax*8]
    
    # accumulator += tmp[i*nj + j] * C[j*nl + l]
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r15
    jmp .loop_j_2
    
.compute_D_il:
    # Compute index: i*nl + l
    mov rax, r13
    imul rax, rcx
    add rax, r14
    
    # Load D[i*nl + l]
    movsd xmm3, [r12 + rax*8]
    
    # Compute beta * D[i*nl + l]
    movsd xmm4, xmm1
    mulsd xmm4, xmm3
    
    # D[i*nl + l] = accumulator + beta * D[i*nl + l]
    addsd xmm2, xmm4
    
    # Store result
    movsd [r12 + rax*8], xmm2
    
    inc r14
    jmp .loop_l_2
    
.next_i_2:
    inc r13
    jmp .loop_i_2
    
.exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
