.text
.globl mm2
mm2:
    # Save callee-saved registers
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Load pointer arguments from stack
    # After 5 pushes (40 bytes): B at rsp+48, C at rsp+56, D at rsp+64
    mov r10, [rsp+48]  # B pointer
    mov r11, [rsp+56]  # C pointer
    mov r12, [rsp+64]  # D pointer
    
    # Arguments in registers:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A, r10 = B, r11 = C, r12 = D
    
    # First loop: compute tmp[i,j] = alpha * sum_k(A[i,k] * B[k,j])
    xor r13, r13        # i = 0
.loop_i1:
    cmp r13, rdi
    jge .end_loop_i1
    
    xor r14, r14        # j = 0
.loop_j1:
    cmp r14, rsi
    jge .end_loop_j1
    
    pxor xmm2, xmm2     # accumulator = 0
    
    xor r15, r15        # k = 0
.loop_k1:
    cmp r15, rdx
    jge .end_loop_k1
    
    # Load A[i*nk + k]
    mov rax, r13
    imul rax, rdx
    add rax, r15
    shl rax, 3
    movsd xmm3, [r9 + rax]
    
    # Load B[k*nj + j]
    mov rax, r15
    imul rax, rsi
    add rax, r14
    shl rax, 3
    movsd xmm4, [r10 + rax]
    
    # Accumulate: tmp_accum += alpha * A[i,k] * B[k,j]
    movsd xmm5, xmm0
    mulsd xmm5, xmm3
    mulsd xmm5, xmm4
    addsd xmm2, xmm5
    
    inc r15
    jmp .loop_k1
    
.end_loop_k1:
    # Store tmp[i*nj + j]
    mov rax, r13
    imul rax, rsi
    add rax, r14
    shl rax, 3
    movsd [r8 + rax], xmm2
    
    inc r14
    jmp .loop_j1
    
.end_loop_j1:
    inc r13
    jmp .loop_i1
    
.end_loop_i1:
    
    # Second loop: D[i,j] = beta*D[i,j] + sum_k(tmp[i,k] * C[k,j])
    xor r13, r13        # i = 0
.loop_i2:
    cmp r13, rdi
    jge .end_loop_i2
    
    xor r14, r14        # j = 0
.loop_j2:
    cmp r14, rcx
    jge .end_loop_j2
    
    # Load D[i*nl + j]
    mov rax, r13
    imul rax, rcx
    add rax, r14
    shl rax, 3
    movsd xmm2, [r12 + rax]
    
    # Multiply by beta
    mulsd xmm2, xmm1
    
    # Accumulate: D += sum_k(tmp[i,k] * C[k,j])
    xor r15, r15        # k = 0
.loop_k2:
    cmp r15, rsi
    jge .end_loop_k2
    
    # Load tmp[i*nj + k]
    mov rax, r13
    imul rax, rsi
    add rax, r15
    shl rax, 3
    movsd xmm3, [r8 + rax]
    
    # Load C[k*nl + j]
    mov rax, r15
    imul rax, rcx
    add rax, r14
    shl rax, 3
    movsd xmm4, [r11 + rax]
    
    # Add tmp[i,k] * C[k,j] to accumulator
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r15
    jmp .loop_k2
    
.end_loop_k2:
    # Store D[i*nl + j]
    mov rax, r13
    imul rax, rcx
    add rax, r14
    shl rax, 3
    movsd [r12 + rax], xmm2
    
    inc r14
    jmp .loop_j2
    
.end_loop_j2:
    inc r13
    jmp .loop_i2
    
.end_loop_i2:
    # Restore callee-saved registers
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
