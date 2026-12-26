.globl mm2
.text

mm2:
    # Save callee-saved registers
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Load pointer arguments from stack
    # After CALL and 5 PUSHes: rsp+40=return addr, rsp+48=B, rsp+56=C, rsp+64=D
    mov r10, [rsp+48]   # B
    mov r11, [rsp+56]   # C
    mov r12, [rsp+64]   # D
    
    # Save floating point arguments
    movsd xmm4, xmm0    # alpha
    movsd xmm5, xmm1    # beta
    
    # Phase 1: tmp = alpha * (A @ B)
    # tmp[i][j] = alpha * sum_k(A[i*nk+k] * B[k*nj+j])
    
    xor r13d, r13d      # i = 0
L_phase1_i:
    cmp r13d, edi       # i < ni?
    jge L_phase1_done
    
    xor r14d, r14d      # j = 0
L_phase1_j:
    cmp r14d, esi       # j < nj?
    jge L_phase1_next_i
    
    xorpd xmm0, xmm0    # sum = 0.0
    xor r15d, r15d      # k = 0
    
L_phase1_k:
    cmp r15d, edx       # k < nk?
    jge L_phase1_end_k
    
    # Load A[i*nk + k]
    mov rax, r13
    imul rax, rdx
    add rax, r15
    movsd xmm1, [r9+rax*8]
    
    # Load B[k*nj + j]
    mov rax, r15
    imul rax, rsi
    add rax, r14
    movsd xmm2, [r10+rax*8]
    
    # Accumulate: sum += A[i*nk+k] * B[k*nj+j]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r15d
    jmp L_phase1_k
    
L_phase1_end_k:
    # Store tmp[i*nj + j] = alpha * sum
    mulsd xmm0, xmm4
    mov rax, r13
    imul rax, rsi
    add rax, r14
    movsd [r8+rax*8], xmm0
    
    inc r14d
    jmp L_phase1_j
    
L_phase1_next_i:
    inc r13d
    jmp L_phase1_i
    
L_phase1_done:
    # Phase 2: D = beta * D + (tmp @ C)
    # D[i][j] = beta * D[i][j] + sum_k(tmp[i*nj+k] * C[k*nl+j])
    
    xor r13d, r13d      # i = 0
L_phase2_i:
    cmp r13d, edi       # i < ni?
    jge L_phase2_done
    
    xor r14d, r14d      # j = 0
L_phase2_j:
    cmp r14d, ecx       # j < nl?
    jge L_phase2_next_i
    
    # Load D[i*nl + j] and multiply by beta
    mov rax, r13
    imul rax, rcx
    add rax, r14
    movsd xmm0, [r12+rax*8]
    mulsd xmm0, xmm5
    
    xor r15d, r15d      # k = 0
L_phase2_k:
    cmp r15d, esi       # k < nj?
    jge L_phase2_end_k
    
    # Load tmp[i*nj + k]
    mov rax, r13
    imul rax, rsi
    add rax, r15
    movsd xmm1, [r8+rax*8]
    
    # Load C[k*nl + j]
    mov rax, r15
    imul rax, rcx
    add rax, r14
    movsd xmm2, [r11+rax*8]
    
    # Accumulate: D[i*nl+j] += tmp[i*nj+k] * C[k*nl+j]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r15d
    jmp L_phase2_k
    
L_phase2_end_k:
    # Store updated D[i*nl + j]
    mov rax, r13
    imul rax, rcx
    add rax, r14
    movsd [r12+rax*8], xmm0
    
    inc r14d
    jmp L_phase2_j
    
L_phase2_next_i:
    inc r13d
    jmp L_phase2_i
    
L_phase2_done:
    # Restore callee-saved registers and return
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
