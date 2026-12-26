.text
.globl mm2

mm2:
    # Save callee-saved registers we'll use as loop counters
    push r13
    push r14
    push r15
    
    # Stack offsets after pushing 3 registers:
    # [rsp+24]: return address
    # [rsp+32]: B, [rsp+40]: C, [rsp+48]: D
    
    # Load additional pointer arguments from stack
    mov r10, [rsp+32]  # B
    mov r11, [rsp+40]  # C
    mov r12, [rsp+48]  # D
    
    # Arguments after loading:
    # rdi: ni, rsi: nj, rdx: nk, rcx: nl
    # xmm0: alpha, xmm1: beta
    # r8: tmp, r9: A, r10: B, r11: C, r12: D
    
    # ========================================
    # First loop: tmp = alpha * A * B
    # ========================================
    xor r13, r13       # i = 0
loop1_i:
    cmp r13, rdi
    jge loop1_i_done
    
    xor r14, r14       # j = 0
loop1_j:
    cmp r14, rsi
    jge loop1_j_done
    
    pxor xmm2, xmm2    # sum = 0.0
    xor r15, r15       # k = 0
loop1_k:
    cmp r15, rdx
    jge loop1_k_done
    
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
    
    # sum += alpha * A[i*nk+k] * B[k*nj+j]
    mulsd xmm3, xmm4
    mulsd xmm3, xmm0
    addsd xmm2, xmm3
    
    inc r15
    jmp loop1_k
    
loop1_k_done:
    # Store tmp[i*nj + j] = sum
    mov rax, r13
    imul rax, rsi
    add rax, r14
    movsd [r8 + rax*8], xmm2
    
    inc r14
    jmp loop1_j
    
loop1_j_done:
    inc r13
    jmp loop1_i
    
loop1_i_done:
    
    # ========================================
    # Second loop: D = D * beta + tmp * C
    # ========================================
    xor r13, r13       # i = 0
loop2_i:
    cmp r13, rdi
    jge loop2_i_done
    
    xor r14, r14       # j = 0
loop2_j:
    cmp r14, rcx
    jge loop2_j_done
    
    # Load and multiply D[i*nl + j] by beta
    mov rax, r13
    imul rax, rcx
    add rax, r14
    movsd xmm2, [r12 + rax*8]
    mulsd xmm2, xmm1
    
    # Compute sum = tmp[i*nj+k] * C[k*nl+j] for all k
    pxor xmm3, xmm3    # sum = 0.0
    xor r15, r15       # k = 0
loop2_k:
    cmp r15, rsi
    jge loop2_k_done
    
    # Load tmp[i*nj + k]
    mov rax, r13
    imul rax, rsi
    add rax, r15
    movsd xmm4, [r8 + rax*8]
    
    # Load C[k*nl + j]
    mov rax, r15
    imul rax, rcx
    add rax, r14
    movsd xmm5, [r11 + rax*8]
    
    # sum += tmp[i*nj+k] * C[k*nl+j]
    mulsd xmm4, xmm5
    addsd xmm3, xmm4
    
    inc r15
    jmp loop2_k
    
loop2_k_done:
    # Store D[i*nl + j] = D[i*nl + j]*beta + sum
    addsd xmm2, xmm3
    mov rax, r13
    imul rax, rcx
    add rax, r14
    movsd [r12 + rax*8], xmm2
    
    inc r14
    jmp loop2_j
    
loop2_j_done:
    inc r13
    jmp loop2_i
    
loop2_i_done:
    
    # Restore callee-saved registers
    pop r15
    pop r14
    pop r13
    ret
