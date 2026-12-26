.globl gemm

gemm:
    # Arguments:
    # rdi = ni (number of rows in A and C)
    # rsi = nj (number of columns in B and C)
    # rdx = nk (number of columns in A, rows in B)
    # xmm0 = alpha
    # xmm1 = beta
    # r8 = C (pointer)
    # r9 = A (pointer)
    # [rsp+8] = B (pointer)
    
    mov r10, [rsp+8]
    
    test rdi, rdi
    jle .done
    test rsi, rsi
    jle .done
    test rdx, rdx
    jle .done
    
    xor r11, r11
    
.loop_i:
    cmp r11, rdi
    jge .done
    
    mov rax, r11
    imul rax, rdx
    mov r14, rax
    
    mov rax, r11
    imul rax, rsi
    mov r15, rax
    
    xor r12, r12
    
.loop_j_check:
    mov rax, r12
    add rax, 4
    cmp rax, rsi
    jg .loop_j_scalar
    
    vxorpd ymm2, ymm2, ymm2
    xor r13, r13
    
.loop_k_vec:
    cmp r13, rdx
    jge .update_c_vec
    
    mov rax, r14
    add rax, r13
    movsd xmm3, [r9 + rax*8]
    vbroadcastsd ymm3, xmm3
    
    mov rax, r13
    imul rax, rsi
    add rax, r12
    vmovupd ymm4, [r10 + rax*8]
    
    vmulpd ymm3, ymm3, ymm4
    vaddpd ymm2, ymm2, ymm3
    
    inc r13
    jmp .loop_k_vec
    
.update_c_vec:
    vbroadcastsd ymm3, xmm0
    vmulpd ymm2, ymm2, ymm3
    
    mov rax, r15
    add rax, r12
    vmovupd ymm3, [r8 + rax*8]
    
    vbroadcastsd ymm4, xmm1
    vmulpd ymm3, ymm3, ymm4
    
    vaddpd ymm2, ymm2, ymm3
    vmovupd [r8 + rax*8], ymm2
    
    add r12, 4
    jmp .loop_j_check
    
.loop_j_scalar:
    cmp r12, rsi
    jge .next_i
    
    xorpd xmm2, xmm2
    xor r13, r13
    
.loop_k_scalar:
    cmp r13, rdx
    jge .update_c_scalar
    
    mov rax, r14
    add rax, r13
    movsd xmm3, [r9 + rax*8]
    
    mov rax, r13
    imul rax, rsi
    add rax, r12
    movsd xmm4, [r10 + rax*8]
    
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r13
    jmp .loop_k_scalar
    
.update_c_scalar:
    mulsd xmm2, xmm0
    
    mov rax, r15
    add rax, r12
    movsd xmm3, [r8 + rax*8]
    mulsd xmm3, xmm1
    addsd xmm2, xmm3
    
    movsd [r8 + rax*8], xmm2
    
    inc r12
    jmp .loop_j_scalar
    
.next_i:
    inc r11
    jmp .loop_i
    
.done:
    ret
