.globl mm2
mm2:
    # Arguments (System V AMD64 ABI):
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # [rsp+8] = B, [rsp+16] = C, [rsp+24] = D (after call instruction)
    
    push rbp
    mov rbp, rsp
    push rbx
    push r13
    push r14
    push r15
    sub rsp, 16
    
    # Save alpha and beta on stack
    movsd [rsp], xmm0        # alpha
    movsd [rsp+8], xmm1      # beta
    
    # Load pointer arguments from stack
    mov r10, [rbp+16]        # B
    mov r11, [rbp+24]        # C
    mov r12, [rbp+32]        # D
    
    # Phase 1: tmp = A * B * alpha
    xor rbx, rbx             # i = 0
.L_i1_loop:
    cmp rbx, rdi
    jge .L_phase2_start
    
    xor r13, r13             # j = 0
.L_j1_loop:
    cmp r13, rsi
    jge .L_i1_next
    
    xorpd xmm2, xmm2         # sum accumulator
    xor r14, r14             # k = 0
    
.L_k1_loop:
    cmp r14, rdx
    jge .L_k1_done
    
    # Load A[i*nk + k]
    mov rax, rbx
    imul rax, rdx
    add rax, r14
    movsd xmm3, [r9 + rax*8]
    
    # Load B[k*nj + j]
    mov rax, r14
    imul rax, rsi
    add rax, r13
    movsd xmm4, [r10 + rax*8]
    
    # Accumulate A[i,k] * B[k,j]
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r14
    jmp .L_k1_loop
    
.L_k1_done:
    # Multiply by alpha and store in tmp[i,j]
    movsd xmm0, [rsp]        # reload alpha
    mulsd xmm2, xmm0
    
    mov rax, rbx
    imul rax, rsi
    add rax, r13
    movsd [r8 + rax*8], xmm2
    
    inc r13
    jmp .L_j1_loop
    
.L_i1_next:
    inc rbx
    jmp .L_i1_loop
    
    # Phase 2: D = beta*D + tmp*C
.L_phase2_start:
    xor rbx, rbx             # i = 0
    
.L_i2_loop:
    cmp rbx, rdi
    jge .L_phase2_end
    
    xor r15, r15             # l = 0
    
.L_l2_loop:
    cmp r15, rcx
    jge .L_i2_next
    
    # Load D[i,l] and scale by beta
    mov rax, rbx
    imul rax, rcx
    add rax, r15
    movsd xmm2, [r12 + rax*8]
    movsd xmm1, [rsp+8]      # reload beta
    mulsd xmm2, xmm1
    
    # Compute sum of tmp[i,j] * C[j,l]
    xorpd xmm3, xmm3         # sum accumulator
    xor r14, r14             # j = 0
    
.L_j2_loop:
    cmp r14, rsi
    jge .L_j2_done
    
    # Load tmp[i*nj + j]
    mov rax, rbx
    imul rax, rsi
    add rax, r14
    movsd xmm4, [r8 + rax*8]
    
    # Load C[j*nl + l]
    mov rax, r14
    imul rax, rcx
    add rax, r15
    movsd xmm5, [r11 + rax*8]
    
    # Accumulate tmp[i,j] * C[j,l]
    mulsd xmm4, xmm5
    addsd xmm3, xmm4
    
    inc r14
    jmp .L_j2_loop
    
.L_j2_done:
    # D[i,l] = beta*D[i,l] + sum
    addsd xmm2, xmm3
    
    # Store result back in D[i,l]
    mov rax, rbx
    imul rax, rcx
    add rax, r15
    movsd [r12 + rax*8], xmm2
    
    inc r15
    jmp .L_l2_loop
    
.L_i2_next:
    inc rbx
    jmp .L_i2_loop
    
.L_phase2_end:
    # Epilogue: restore stack and registers
    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop rbx
    pop rbp
    ret
