.text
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
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments for later use
    mov %rdi, %r12          # r12 = ni
    mov %rsi, %r13          # r13 = nj
    mov %rdx, %r14          # r14 = nk
    mov %rcx, %r15          # r15 = C
    # xmm0 = alpha (already in place)
    # xmm1 = beta (already in place)
    # r8 = A (already in place)
    # r9 = B (already in place)
    
    xor %rbx, %rbx          # rbx = i (loop counter)
    
.L_i_loop:
    cmp %r12, %rbx
    jge .L_end
    
    # Calculate C row offset: i * nj
    mov %rbx, %rax
    imul %r13, %rax         # rax = i * nj
    
    # First pass: multiply C row by beta
    xor %rcx, %rcx          # rcx = j (column counter)
    
.L_beta_loop:
    cmp %r13, %rcx
    jge .L_beta_done
    
    # Calculate index: i*nj + j
    mov %rax, %r10
    add %rcx, %r10
    
    # Load C[i*nj + j], multiply by beta, store back
    movsd (%r15, %r10, 8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r15, %r10, 8)
    
    inc %rcx
    jmp .L_beta_loop
    
.L_beta_done:
    # Recalculate row offset for k loop
    mov %rbx, %rax
    imul %r13, %rax         # rax = i * nj
    
    xor %r10, %r10          # r10 = k (loop counter)
    
.L_k_loop:
    cmp %r14, %r10
    jge .L_k_done
    
    # Calculate A element: A[i*nk + k]
    mov %rbx, %r11
    imul %r14, %r11         # r11 = i * nk
    add %r10, %r11
    movsd (%r8, %r11, 8), %xmm2  # xmm2 = A[i*nk + k]
    mulsd %xmm0, %xmm2      # xmm2 = alpha * A[i*nk + k]
    
    xor %rcx, %rcx          # rcx = j (column counter)
    
.L_j_loop:
    cmp %r13, %rcx
    jge .L_j_done
    
    # Calculate B element: B[k*nj + j]
    mov %r10, %r11
    imul %r13, %r11         # r11 = k * nj
    add %rcx, %r11
    movsd (%r9, %r11, 8), %xmm3  # xmm3 = B[k*nj + j]
    mulsd %xmm2, %xmm3      # xmm3 = alpha * A[i*nk + k] * B[k*nj + j]
    
    # Load C[i*nj + j]
    mov %rax, %r11
    add %rcx, %r11
    movsd (%r15, %r11, 8), %xmm4  # xmm4 = C[i*nj + j]
    addsd %xmm3, %xmm4      # xmm4 += alpha * A[i*nk + k] * B[k*nj + j]
    
    # Store back C[i*nj + j]
    movsd %xmm4, (%r15, %r11, 8)
    
    inc %rcx
    jmp .L_j_loop
    
.L_j_done:
    inc %r10
    jmp .L_k_loop
    
.L_k_done:
    inc %rbx
    jmp .L_i_loop

.L_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
