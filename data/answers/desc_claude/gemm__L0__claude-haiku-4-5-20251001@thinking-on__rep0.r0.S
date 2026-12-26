.globl gemm

gemm:
    # void gemm(long ni, long nj, long nk, double alpha, double beta, 
    #           double *C, const double *A, const double *B)
    # 
    # Arguments (System V x86-64):
    #   rdi = ni
    #   rsi = nj
    #   rdx = nk
    #   xmm0 = alpha (double)
    #   xmm1 = beta (double)
    #   rcx = C (pointer)
    #   r8 = A (pointer)
    #   r9 = B (pointer)
    #
    # Computes: C = beta*C + alpha*A*B (matrix multiplication with scaling)
    
    push rbx
    
    # Check if ni <= 0
    test rdi, rdi
    jle .Ldone
    
    xor r10, r10            # i = 0
    
.Li_loop:
    cmp r10, rdi            # while i < ni
    jge .Ldone
    
    # Compute C_offset = i * nj (element index, not byte offset)
    mov rbx, r10
    imul rbx, rsi
    
    # Phase 1: Scale C[i, j] by beta for all j
    xor r11, r11            # j = 0
    
.Lscale_j:
    cmp r11, rsi            # while j < nj
    jge .Lk_init
    
    # Calculate index = i*nj + j
    mov rax, rbx
    add rax, r11
    
    # C[index] *= beta
    movsd xmm2, [rcx + rax*8]
    mulsd xmm2, xmm1
    movsd [rcx + rax*8], xmm2
    
    inc r11
    jmp .Lscale_j
    
.Lk_init:
    xor r12, r12            # k = 0
    
.Lk_loop:
    cmp r12, rdx            # while k < nk
    jge .Li_next
    
    # Load A[i*nk + k] and pre-multiply by alpha
    mov rax, r10
    imul rax, rdx
    add rax, r12
    
    movsd xmm2, [r8 + rax*8]
    mulsd xmm2, xmm0        # xmm2 = alpha * A[i, k]
    
    # Phase 2: Update C[i, j] for all j using A[i,k] * B[k,j]
    xor r11, r11            # j = 0
    
.Lj_loop:
    cmp r11, rsi            # while j < nj
    jge .Lk_next
    
    # Load B[k*nj + j]
    mov rax, r12
    imul rax, rsi
    add rax, r11
    
    movsd xmm3, [r9 + rax*8]
    
    # Compute alpha * A[i,k] * B[k,j]
    movsd xmm4, xmm2
    mulsd xmm4, xmm3
    
    # C[i*nj + j] += alpha * A[i,k] * B[k,j]
    mov rax, rbx
    add rax, r11
    
    movsd xmm5, [rcx + rax*8]
    addsd xmm5, xmm4
    movsd [rcx + rax*8], xmm5
    
    inc r11
    jmp .Lj_loop
    
.Lk_next:
    inc r12
    jmp .Lk_loop
    
.Li_next:
    inc r10
    jmp .Li_loop
    
.Ldone:
    pop rbx
    ret
