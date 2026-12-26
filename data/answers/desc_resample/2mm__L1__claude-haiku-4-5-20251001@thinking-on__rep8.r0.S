.text
.globl mm2

mm2:
    push rbp
    mov rbp, rsp
    
    # Arguments:
    # rdi: ni, rsi: nj, rdx: nk, rcx: nl
    # xmm0: alpha, xmm1: beta
    # r8: tmp, r9: A
    # [rbp + 16]: B, [rbp + 24]: C, [rbp + 32]: D
    
    # Save pointers
    mov r10, r8           # tmp
    mov r11, r9           # A
    mov r12, [rbp + 16]   # B
    mov r13, [rbp + 24]   # C
    mov r14, [rbp + 32]   # D
    
    # Save alpha and beta
    movsd xmm2, xmm0  # alpha
    movsd xmm3, xmm1  # beta
    
    # First part: tmp = alpha * A * B
    xor r15, r15      # i = 0
.loop_i1:
    cmp r15, rdi      # i < ni?
    jge .end_i1
    
    xor r8, r8        # j = 0
.loop_j1:
    cmp r8, rsi       # j < nj?
    jge .end_j1
    
    xorpd xmm4, xmm4  # sum = 0
    
    xor r9, r9        # k = 0
.loop_k1:
    cmp r9, rdx       # k < nk?
    jge .end_k1
    
    # Load A[i*nk + k]
    mov rax, r15
    imul rax, rdx
    add rax, r9
    movsd xmm5, [r11 + rax*8]
    
    # Load B[k*nj + j]
    mov rax, r9
    imul rax, rsi
    add rax, r8
    movsd xmm6, [r12 + rax*8]
    
    # sum += A[i*nk + k] * B[k*nj + j]
    mulsd xmm5, xmm6
    addsd xmm4, xmm5
    
    inc r9
    jmp .loop_k1
.end_k1:
    
    # tmp[i*nj + j] = alpha * sum
    mulsd xmm4, xmm2
    
    # Store to tmp
    mov rax, r15
    imul rax, rsi
    add rax, r8
    movsd [r10 + rax*8], xmm4
    
    inc r8
    jmp .loop_j1
.end_j1:
    
    inc r15
    jmp .loop_i1
.end_i1:
    
    # Second part: D = beta * D + tmp * C
    xor r15, r15      # i = 0
.loop_i2:
    cmp r15, rdi      # i < ni?
    jge .end_i2
    
    xor r8, r8        # j = 0
.loop_j2:
    cmp r8, rcx       # j < nl?
    jge .end_j2
    
    # Load D[i*nl + j] and multiply by beta
    mov rax, r15
    imul rax, rcx
    add rax, r8
    movsd xmm4, [r14 + rax*8]
    mulsd xmm4, xmm3
    
    xorpd xmm5, xmm5  # sum = 0
    
    xor r9, r9        # k = 0
.loop_k2:
    cmp r9, rsi       # k < nj?
    jge .end_k2
    
    # Load tmp[i*nj + k]
    mov rax, r15
    imul rax, rsi
    add rax, r9
    movsd xmm6, [r10 + rax*8]
    
    # Load C[k*nl + j]
    mov rax, r9
    imul rax, rcx
    add rax, r8
    movsd xmm7, [r13 + rax*8]
    
    # sum += tmp[i*nj + k] * C[k*nl + j]
    mulsd xmm6, xmm7
    addsd xmm5, xmm6
    
    inc r9
    jmp .loop_k2
.end_k2:
    
    # D[i*nl + j] = beta * D[i*nl + j] + sum
    addsd xmm4, xmm5
    
    # Store to D
    mov rax, r15
    imul rax, rcx
    add rax, r8
    movsd [r14 + rax*8], xmm4
    
    inc r8
    jmp .loop_j2
.end_j2:
    
    inc r15
    jmp .loop_i2
.end_i2:
    
    pop rbp
    ret
