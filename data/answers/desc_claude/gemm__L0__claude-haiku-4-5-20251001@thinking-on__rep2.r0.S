.globl gemm
gemm:
    push rbp
    mov rbp, rsp
    push r12
    push r13
    
    xor r10, r10
.Lgemm_i_loop:
    cmp r10, rdi
    jge .Lgemm_done
    
    xor r11, r11
.Lgemm_j_loop:
    cmp r11, rsi
    jge .Lgemm_j_done
    
    mov rax, rsi
    sub rax, r11
    cmp rax, 4
    jl .Lgemm_j_scalar
    
    # VECTOR version: process 4 elements at a time
    
    mov rax, r10
    imul rax, rsi
    add rax, r11
    shl rax, 3
    add rax, rcx
    mov r12, rax
    
    vmovupd ymm2, [rax]
    vmulpd ymm2, ymm2, ymm1
    
    xor r13, r13
.Lgemm_k_loop_vec:
    cmp r13, rdx
    jge .Lgemm_k_done_vec
    
    mov rax, r10
    imul rax, rdx
    add rax, r13
    movsd xmm3, [r8 + rax*8]
    mulsd xmm3, xmm0
    vbroadcastsd %xmm3, %ymm3
    
    mov rax, r13
    imul rax, rsi
    add rax, r11
    vmovupd ymm4, [r9 + rax*8]
    
    vmulpd ymm4, ymm4, ymm3
    vaddpd ymm2, ymm2, ymm4
    
    inc r13
    jmp .Lgemm_k_loop_vec
    
.Lgemm_k_done_vec:
    vmovupd [r12], ymm2
    add r11, 4
    jmp .Lgemm_j_loop
    
.Lgemm_j_scalar:
    # Scalar version: process remaining elements
    
    mov rax, r10
    imul rax, rsi
    add rax, r11
    movsd xmm2, [rcx + rax*8]
    mulsd xmm2, xmm1
    
    xor r13, r13
.Lgemm_k_loop_scalar:
    cmp r13, rdx
    jge .Lgemm_k_done_scalar
    
    mov rax, r10
    imul rax, rdx
    add rax, r13
    movsd xmm3, [r8 + rax*8]
    
    mov rax, r13
    imul rax, rsi
    add rax, r11
    movsd xmm4, [r9 + rax*8]
    
    mulsd xmm3, xmm0
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r13
    jmp .Lgemm_k_loop_scalar
    
.Lgemm_k_done_scalar:
    mov rax, r10
    imul rax, rsi
    add rax, r11
    movsd [rcx + rax*8], xmm2
    
    inc r11
    jmp .Lgemm_j_loop
    
.Lgemm_j_done:
    inc r10
    jmp .Lgemm_i_loop
    
.Lgemm_done:
    pop r13
    pop r12
    pop rbp
    ret
