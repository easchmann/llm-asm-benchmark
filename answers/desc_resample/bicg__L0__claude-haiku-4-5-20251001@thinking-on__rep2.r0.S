.globl bicg
bicg:
    push rbp
    mov rbp, rsp
    
    cmp rdi, 0
    jle done
    cmp rsi, 0
    jle done
    
    mov r10, [rsp + 16]
    
    vxorpd ymm0, ymm0, ymm0
    xor r11, r11
    
init_s:
    cmp r11, rdi
    jge init_s_done
    mov rax, rdi
    sub rax, r11
    cmp rax, 4
    jl init_s_scalar
    vmovupd [rcx + r11*8], ymm0
    add r11, 4
    jmp init_s
    
init_s_scalar:
    movsd [rcx + r11*8], xmm0
    inc r11
    jmp init_s
    
init_s_done:
    xor r11, r11
    
loop_i:
    cmp r11, rsi
    jge done
    
    vxorpd xmm1, xmm1, xmm1
    movsd [r8 + r11*8], xmm1
    
    movsd xmm1, [r10 + r11*8]
    vpbroadcastsd ymm1, xmm1
    
    xor r12, r12
    vxorpd ymm2, ymm2, ymm2
    
loop_j:
    cmp r12, rdi
    jge loop_j_done
    
    mov rax, r11
    imul rax, rdi
    add rax, r12
    shl rax, 3
    
    mov rbx, rdi
    sub rbx, r12
    cmp rbx, 4
    jl loop_j_scalar
    
    vmovupd ymm3, [rdx + rax]
    vmovupd ymm4, [r9 + r12*8]
    vmovupd ymm5, [rcx + r12*8]
    
    vmulpd ymm0, ymm1, ymm3
    vaddpd ymm5, ymm5, ymm0
    vmovupd [rcx + r12*8], ymm5
    
    vmulpd ymm0, ymm3, ymm4
    vaddpd ymm2, ymm2, ymm0
    
    add r12, 4
    jmp loop_j
    
loop_j_scalar:
    cmp r12, rdi
    jge loop_j_done
    
    mov rax, r11
    imul rax, rdi
    add rax, r12
    shl rax, 3
    
    movsd xmm3, [rdx + rax]
    movsd xmm4, [r9 + r12*8]
    movsd xmm5, [rcx + r12*8]
    
    movsd xmm0, xmm1
    mulsd xmm0, xmm3
    addsd xmm5, xmm0
    movsd [rcx + r12*8], xmm5
    
    movsd xmm0, xmm3
    mulsd xmm0, xmm4
    addsd xmm2, xmm0
    
    inc r12
    jmp loop_j
    
loop_j_done:
    vextractf128 xmm0, ymm2, 1
    vaddpd xmm0, xmm0, xmm2
    movapd xmm3, xmm0
    unpckhpd xmm3, xmm3
    addsd xmm0, xmm3
    
    movsd [r8 + r11*8], xmm0
    
    inc r11
    jmp loop_i
    
done:
    pop rbp
    ret
