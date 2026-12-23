.text
.globl gemm
.type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# SysV ABI:
# rdi = ni
# rsi = nj
# rdx = nk
# xmm0 = alpha
# xmm1 = beta
# r8  = C
# r9  = A
# [rsp+8] = B (8th argument, on stack)

gemm:
    push rbp
    mov rbp, rsp
    push r12
    push r13
    push r14
    push r15
    push rbx
    push r11

    # Load arguments
    mov r12, rdi      # r12 = ni
    mov r13, rsi      # r13 = nj
    mov r14, rdx      # r14 = nk
    movapd xmm4, xmm0 # xmm4 = alpha
    movapd xmm5, xmm1 # xmm5 = beta
    mov r15, r8       # r15 = C
    mov rbx, r9       # rbx = A
    mov r11, [rbp+8]  # r11 = B

    # i = 0
    xor rax, rax
.row_loop:
    cmp rax, r12
    jge .end

    # rax = i
    # Compute C_row = C + i * nj
    # Compute A_row = A + i * nk
    
    # Use rdi, rsi, rdx as temporaries (they're caller-saved, already saved original args)
    
    # C_row = C + i * nj
    mov rdi, rax
    imul rdi, r13     # rdi = i * nj
    shl rdi, 3        # rdi = i * nj * 8
    add rdi, r15      # rdi = &C[i][0]
    
    # A_row = A + i * nk
    mov rsi, rax
    imul rsi, r14     # rsi = i * nk
    shl rsi, 3        # rsi = i * nk * 8
    add rsi, rbx      # rsi = &A[i][0]
    
    # Apply beta to C[i][j] for j = 0..nj-1
    xor rcx, rcx      # j = 0
.beta_loop:
    cmp rcx, r13
    jge .beta_done
    # C[i][j] at rdi + j*8
    lea rdx, [rdi + rcx*8]
    movsd xmm0, [rdx]
    mulsd xmm0, xmm5  # * beta
    movsd [rdx], xmm0
    inc rcx
    jmp .beta_loop
.beta_done:
    
    # k = 0
    xor rdx, rdx
.k_loop:
    cmp rdx, r14
    jge .k_done
    
    # Load A[i][k] from A_row + k*8
    lea rcx, [rsi + rdx*8]
    movsd xmm0, [rcx]
    mulsd xmm0, xmm4  # xmm0 = alpha * A[i][k]
    
    # B_row_k = B + k * nj
    mov r8, rdx
    imul r8, r13      # r8 = k * nj
    shl r8, 3         # r8 = k * nj * 8
    add r8, r11       # r8 = &B[k][0]
    
    # For each j: C[i][j] += xmm0 * B[k][j]
    xor rcx, rcx      # j = 0
.j_loop:
    cmp rcx, r13
    jge .j_done
    # C[i][j] at rdi + j*8, B[k][j] at r8 + j*8
    lea r9, [rdi + rcx*8]
    lea r10, [r8 + rcx*8]
    movsd xmm1, [r10]  # B[k][j]
    mulsd xmm1, xmm0   # * (alpha * A[i][k])
    movsd xmm2, [r9]   # C[i][j]
    addsd xmm2, xmm1
    movsd [r9], xmm2
    inc rcx
    jmp .j_loop
.j_done:
    
    inc rdx
    jmp .k_loop
.k_done:
    
    inc rax
    jmp .row_loop

.end:
    pop r11
    pop rbx
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    ret
