.globl gemm
gemm:
    # Arguments (System V AMD64 ABI):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = C
    # r8 = A
    # r9 = B
    
    push %r12
    push %r13
    
    xor %r10, %r10          # i = 0
    
.L_i_loop:
    cmp %r10, %rdi          # if i >= ni
    jge .L_i_done
    
    xor %r11, %r11          # j = 0
    
.L_j_loop:
    cmp %r11, %rsi          # if j >= nj
    jge .L_j_next_i
    
    # Calculate C index: i*nj + j
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    
    # Load C[i][j] and scale by beta
    movsd (%rcx, %rax, 8), %xmm2
    mulsd %xmm1, %xmm2      # C[i][j] *= beta
    
    # Initialize accumulator for dot product
    xorpd %xmm3, %xmm3      # accumulator = 0.0
    
    xor %r12, %r12          # k = 0
    
.L_k_loop:
    cmp %r12, %rdx          # if k >= nk
    jge .L_k_done
    
    # Load A[i][k] where A is ni x nk
    mov %r10, %rax
    imul %rdx, %rax         # i * nk
    add %r12, %rax          # + k
    movsd (%r8, %rax, 8), %xmm4
    
    # Load B[k][j] where B is nk x nj
    mov %r12, %rax
    imul %rsi, %rax         # k * nj
    add %r11, %rax          # + j
    movsd (%r9, %rax, 8), %xmm5
    
    # Multiply and accumulate: xmm3 += A[i][k] * B[k][j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %r12
    jmp .L_k_loop
    
.L_k_done:
    # Scale accumulator by alpha and add to C
    mulsd %xmm0, %xmm3      # accumulator *= alpha
    addsd %xmm3, %xmm2      # C[i][j] = beta*C[i][j] + alpha*sum
    
    # Store result back to C[i][j]
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    movsd %xmm2, (%rcx, %rax, 8)
    
    inc %r11
    jmp .L_j_loop
    
.L_j_next_i:
    inc %r10
    jmp .L_i_loop
    
.L_i_done:
    pop %r13
    pop %r12
    ret
