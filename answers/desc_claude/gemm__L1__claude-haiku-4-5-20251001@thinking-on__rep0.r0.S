.globl gemm
.text
.align 16

gemm:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    
    xor r10, r10        # i = 0
    
.loop_i:
    cmp r10, rdi        # while i < ni
    jge .exit_i
    
    mov r11, r10
    imul r11, rsi       # r11 = i * nj
    
    # Scale C[i, :] by beta
    xor r12, r12        # j = 0
    
    cmp rsi, 4
    jl .scale_scalar
    
    mov r14, rsi
    sub r14, 3          # r14 = nj - 3
    
.scale_avx2:
    cmp r12, r14
    jge .scale_scalar
    
    mov rax, r11
    add rax, r12
    vmovupd ymm2, [rcx + rax*8]
    vbroadcastsd ymm3, xmm1
    vmulpd ymm2, ymm2, ymm3
    vmovupd [rcx + rax*8], ymm2
    
    add r12, 4
    jmp .scale_avx2
    
.scale_scalar:
    cmp r12, rsi
    jge .scale_done
    
    mov rax, r11
    add rax, r12
    movsd xmm2, [rcx + rax*8]
    mulsd xmm2, xmm1
    movsd [rcx + rax*8], xmm2
    
    inc r12
    jmp .scale_scalar
    
.scale_done:
    
    # k loop: add alpha * A[i, k] * B[k, j] for all k, j
    xor r13, r13        # k = 0
    
.loop_k:
    cmp r13, rdx        # while k < nk
    jge .exit_k
    
    # Load A[i, k] and multiply by alpha
    mov rax, r10
    imul rax, rdx
    add rax, r13
    movsd xmm2, [r8 + rax*8]
    mulsd xmm2, xmm0    # xmm2 = alpha * A[i, k]
    
    xor r12, r12        # j = 0
    
    cmp rsi, 4
    jl .accum_scalar
    
    mov r14, rsi
    sub r14, 3
    
.accum_avx2:
    cmp r12, r14
    jge .accum_scalar
    
    # Load B[k, j..j+3]
    mov rax, r13
    imul rax, rsi
    add rax, r12
    vmovupd ymm3, [r9 + rax*8]
    
    # Broadcast alpha*A[i,k] and multiply
    vbroadcastsd ymm4, xmm2
    vmulpd ymm3, ymm3, ymm4
    
    # Load C[i, j..j+3], add, and store
    mov rax, r11
    add rax, r12
    vmovupd ymm5, [rcx + rax*8]
    vaddpd ymm5, ymm5, ymm3
    vmovupd [rcx + rax*8], ymm5
    
    add r12, 4
    jmp .accum_avx2
    
.accum_scalar:
    cmp r12, rsi
    jge .exit_j
    
    # Load B[k, j]
    mov rax, r13
    imul rax, rsi
    add rax, r12
    movsd xmm3, [r9 + rax*8]
    
    # Compute alpha * A[i, k] * B[k, j]
    movsd xmm4, xmm2
    mulsd xmm4, xmm3
    
    # Add to C[i, j]
    mov rax, r11
    add rax, r12
    addsd xmm4, [rcx + rax*8]
    movsd [rcx + rax*8], xmm4
    
    inc r12
    jmp .accum_scalar
    
.exit_j:
    
    inc r13
    jmp .loop_k
    
.exit_k:
    
    inc r10
    jmp .loop_i
    
.exit_i:
    
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
