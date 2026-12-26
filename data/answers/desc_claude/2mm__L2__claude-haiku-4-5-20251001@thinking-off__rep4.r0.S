.globl mm2
.text

mm2:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40
    
    # Arguments
    mov r12, rdi            # ni
    mov r13, rsi            # nj
    mov r14, rdx            # nk
    mov r15, rcx            # nl
    movsd [rsp], xmm0       # alpha
    movsd [rsp+8], xmm1     # beta
    mov [rsp+16], r8        # tmp
    mov [rsp+24], r9        # A
    
    mov r8, [rbp+16]        # B
    mov r9, [rbp+24]        # C
    mov r10, [rbp+32]       # D
    mov [rsp+32], r10       # save D
    
    # Phase 1: tmp = alpha * A * B (ni x nj matrix)
    xor r11, r11            # i = 0
.L_i_ab:
    cmp r11, r12
    jge .L_i_ab_done
    
    xor r10, r10            # j = 0
.L_j_ab:
    cmp r10, r13
    jge .L_j_ab_done
    
    pxor xmm2, xmm2         # accumulator = 0
    xor rcx, rcx            # k = 0
.L_k_ab:
    cmp rcx, r14
    jge .L_k_ab_done
    
    mov rax, r11
    imul rax, r14
    add rax, rcx
    movsd xmm3, [[rsp+24] + rax*8]  # A[i*nk+k]
    
    mov rax, rcx
    imul rax, r13
    add rax, r10
    movsd xmm4, [r8 + rax*8]  # B[k*nj+j]
    
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    inc rcx
    jmp .L_k_ab
.L_k_ab_done:
    
    mulsd xmm2, [rsp]       # multiply by alpha
    mov rax, r11
    imul rax, r13
    add rax, r10
    movsd [[rsp+16] + rax*8], xmm2  # tmp[i*nj+j]
    
    inc r10
    jmp .L_j_ab
.L_j_ab_done:
    inc r11
    jmp .L_i_ab
.L_i_ab_done:
    
    # Phase 2: D = tmp * C + beta * D (ni x nl matrix)
    xor r11, r11            # i = 0
.L_i_final:
    cmp r11, r12
    jge .L_i_final_done
    
    xor r10, r10            # l = 0
.L_l_final:
    cmp r10, r15
    jge .L_l_final_done
    
    pxor xmm2, xmm2         # accumulator = 0
    xor rcx, rcx            # j = 0
.L_j_final:
    cmp rcx, r13
    jge .L_j_final_done
    
    mov rax, r11
    imul rax, r13
    add rax, rcx
    movsd xmm3, [[rsp+16] + rax*8]  # tmp[i*nj+j]
    
    mov rax, rcx
    imul rax, r15
    add rax, r10
    movsd xmm4, [r9 + rax*8]  # C[j*nl+l]
    
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    inc rcx
    jmp .L_j_final
.L_j_final_done:
    
    mov rax, r11
    imul rax, r15
    add rax, r10
    mov rcx, [rsp+32]
    movsd xmm3, [rcx + rax*8]  # D[i*nl+l]
    mulsd xmm3, [rsp+8]    # multiply by beta
    addsd xmm2, xmm3
    movsd [rcx + rax*8], xmm2  # D[i*nl+l] = result
    
    inc r10
    jmp .L_l_final
.L_l_final_done:
    inc r11
    jmp .L_i_final
.L_i_final_done:
    
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
