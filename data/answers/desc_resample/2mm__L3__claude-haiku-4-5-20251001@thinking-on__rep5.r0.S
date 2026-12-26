.globl mm2
.text

mm2:
    push rbp
    mov rbp, rsp
    
    # Save callee-saved registers
    push r12
    push r13
    push r14
    push r15
    
    # Load arguments from stack
    # [rbp+16]: B, [rbp+24]: C, [rbp+32]: D
    mov r10, [rbp+16]  # B
    mov r11, [rbp+24]  # C
    mov r12, [rbp+32]  # D
    
    # Arguments in registers:
    # rdi: ni, rsi: nj, rdx: nk, rcx: nl
    # xmm0: alpha, xmm1: beta
    # r8: tmp, r9: A
    # r10: B, r11: C, r12: D
    
    # === Step 1: Scale D by beta ===
    # D[i,j] *= beta
    xor r13, r13
.scale_i:
    cmp r13, rdi
    jge .scale_done
    
    xor r14, r14
.scale_j:
    cmp r14, rcx
    jge .scale_i_next
    
    # Offset: i*nl + j
    mov rax, r13
    imul rax, rcx
    add rax, r14
    shl rax, 3
    
    movsd xmm2, [r12 + rax]
    mulsd xmm2, xmm1
    movsd [r12 + rax], xmm2
    
    inc r14
    jmp .scale_j
    
.scale_i_next:
    inc r13
    jmp .scale_i
    
.scale_done:
    # === Step 2: Compute tmp = A * B ===
    # tmp[i,j] = sum_k A[i,k] * B[k,j]
    xor r13, r13
.matmul_i:
    cmp r13, rdi
    jge .matmul_done
    
    xor r14, r14
.matmul_j:
    cmp r14, rsi
    jge .matmul_i_next
    
    pxor xmm2, xmm2
    xor r15, r15
.matmul_k:
    cmp r15, rdx
    jge .matmul_k_done
    
    # A[i,k]: offset i*nk + k
    mov rax, r13
    imul rax, rdx
    add rax, r15
    shl rax, 3
    movsd xmm3, [r9 + rax]
    
    # B[k,j]: offset k*nj + j
    mov rax, r15
    imul rax, rsi
    add rax, r14
    shl rax, 3
    movsd xmm4, [r10 + rax]
    
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r15
    jmp .matmul_k
    
.matmul_k_done:
    # tmp[i,j]: offset i*nj + j
    mov rax, r13
    imul rax, rsi
    add rax, r14
    shl rax, 3
    movsd [r8 + rax], xmm2
    
    inc r14
    jmp .matmul_j
    
.matmul_i_next:
    inc r13
    jmp .matmul_i
    
.matmul_done:
    # === Step 3: D += alpha * tmp * C ===
    # D[i,l] += alpha * sum_j tmp[i,j] * C[j,l]
    xor r13, r13
.final_i:
    cmp r13, rdi
    jge .final_done
    
    xor r14, r14
.final_l:
    cmp r14, rcx
    jge .final_i_next
    
    pxor xmm2, xmm2
    xor r15, r15
.final_j:
    cmp r15, rsi
    jge .final_j_done
    
    # tmp[i,j]: offset i*nj + j
    mov rax, r13
    imul rax, rsi
    add rax, r15
    shl rax, 3
    movsd xmm3, [r8 + rax]
    
    # C[j,l]: offset j*nl + l
    mov rax, r15
    imul rax, rcx
    add rax, r14
    shl rax, 3
    movsd xmm4, [r11 + rax]
    
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r15
    jmp .final_j
    
.final_j_done:
    # D[i,l] += alpha * sum
    mov rax, r13
    imul rax, rcx
    add rax, r14
    shl rax, 3
    
    movsd xmm3, [r12 + rax]
    mulsd xmm2, xmm0
    addsd xmm3, xmm2
    movsd [r12 + rax], xmm3
    
    inc r14
    jmp .final_l
    
.final_i_next:
    inc r13
    jmp .final_i
    
.final_done:
    pop r15
    pop r14
    pop r13
    pop r12
    
    leave
    ret
