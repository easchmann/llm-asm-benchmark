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
    
    # Check if ni <= 0
    cmp $0, %r12
    jle .L_end
    
    # Check if nj <= 0
    cmp $0, %r13
    jle .L_end
    
    # Check if nk <= 0
    cmp $0, %r14
    jle .L_zero_multiply
    
    xor %rbx, %rbx          # rbx = i (loop counter)
    
.L_i_loop:
    cmp %rbx, %r12
    jle .L_end
    
    # Calculate C row offset: i * nj
    mov %rbx, %rax
    imul %r13, %rax         # rax = i * nj
    
    # First pass: multiply C row by beta
    xor %rcx, %rcx          # rcx = j (column counter)
    
.L_beta_loop:
    cmp %rcx, %r13
    jle .L_beta_done
    
    mov %r15, %rdx          # rdx = C base
    mov (%rdx, %rax, 8), %xmm2  # load C[i*nj + j]
    add $8, %rax
    mulsd %xmm1, %xmm2      # C[i*nj + j] *= beta
    sub $8, %rax
    mov %r15, %rdx
    movsd %xmm2, (%rdx, %rax, 8)  # store back
    add $8, %rax
    inc %rcx
    jmp .L_beta_loop
    
.L_beta_done:
    # Recalculate row offset for k loop
    mov %rbx, %rax
    imul %r13, %rax         # rax = i * nj
    
    xor %r10, %r10          # r10 = k (loop counter)
    
.L_k_loop:
    cmp %r10, %r14
    jge .L_k_done
    
    # Calculate A element: A[i*nk + k]
    mov %rbx, %r11
    imul %r14, %r11         # r11 = i * nk
    add %r10, %r11
    mov %r8, %rdx
    movsd (%rdx, %r11, 8), %xmm2  # xmm2 = A[i*nk + k]
    mulsd %xmm0, %xmm2      # xmm2 = alpha * A[i*nk + k]
    
    xor %rcx, %rcx          # rcx = j (column counter)
    
.L_j_loop:
    cmp %rcx, %r13
    jge .L_j_done
    
    # Calculate B element: B[k*nj + j]
    mov %r10, %r11
    imul %r13, %r11         # r11 = k * nj
    add %rcx, %r11
    mov %r9, %rdx
    movsd (%rdx, %r11, 8), %xmm3  # xmm3 = B[k*nj + j]
    mulsd %xmm2, %xmm3      # xmm3 = alpha * A[i*nk + k] * B[k*nj + j]
    
    # Load C[i*nj + j]
    mov %rbx, %r11
    imul %r13, %r11         # r11 = i * nj
    add %rcx, %r11
    mov %r15, %rdx
    movsd (%rdx, %r11, 8), %xmm4  # xmm4 = C[i*nj + j]
    addsd %xmm3, %xmm4      # xmm4 += alpha * A[i*nk + k] * B[k*nj + j]
    
    # Store back C[i*nj + j]
    movsd %xmm4, (%rdx, %r11, 8)
    
    inc %rcx
    jmp .L_j_loop
    
.L_j_done:
    inc %r10
    jmp .L_k_loop
    
.L_k_done:
    inc %rbx
    jmp .L_i_loop

.L_zero_multiply:
    # nk == 0, so just multiply C by beta
    xor %rbx, %rbx          # rbx = i
    
.L_zero_i_loop:
    cmp %rbx, %r12
    jge .L_end
    
    mov %rbx, %rax
    imul %r13, %rax         # rax = i * nj
    xor %rcx, %rcx          # rcx = j
    
.L_zero_j_loop:
    cmp %rcx, %r13
    jge .L_zero_i_done
    
    mov %r15, %rdx
    mov (%rdx, %rax, 8), %xmm2
    add $8, %rax
    mulsd %xmm1, %xmm2
    sub $8, %rax
    movsd %xmm2, (%rdx, %rax, 8)
    add $8, %rax
    inc %rcx
    jmp .L_zero_j_loop
    
.L_zero_i_done:
    inc %rbx
    jmp .L_zero_i_loop

.L_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
