.globl gemm

.text
gemm:
    # Arguments (System V AMD64 ABI):
    # rdi = ni (number of rows in C and A)
    # rsi = nj (number of columns in C and B)
    # rdx = nk (number of columns in A, rows in B)
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = C (pointer to ni x nj matrix)
    # r8  = A (pointer to ni x nk matrix)
    # r9  = B (pointer to nk x nj matrix)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12        # r12 = ni
    mov %rsi, %r13        # r13 = nj
    mov %rdx, %r14        # r14 = nk
    movsd %xmm0, -8(%rsp) # save alpha on stack
    sub $8, %rsp
    movsd %xmm1, (%rsp)   # save beta on stack
    mov %rcx, %r15        # r15 = C
    mov %r8, %rbx         # rbx = A
    
    # r9 = B (already there)
    
    xor %r10, %r10        # r10 = i (row index for C)
    
.L_row_loop:
    cmp %r12, %r10
    jge .L_done
    
    # Scale C[i][0..nj-1] by beta
    xor %r11, %r11        # r11 = j (column index)
    movsd (%rsp), %xmm1   # reload beta
    
.L_scale_loop:
    cmp %r13, %r11
    jge .L_scale_done
    
    # C[i*nj + j] *= beta
    mov %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r15, %rax, 8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r15, %rax, 8)
    
    inc %r11
    jmp .L_scale_loop
    
.L_scale_done:
    # Inner product loop: for k in 0..nk-1
    xor %rcx, %rcx        # rcx = k
    
.L_k_loop:
    cmp %r14, %rcx
    jge .L_k_done
    
    # Load A[i][k]
    mov %r10, %rax
    imul %r14, %rax
    add %rcx, %rax
    movsd (%rbx, %rax, 8), %xmm0  # xmm0 = A[i][k]
    movsd -8(%rsp), %xmm1         # reload alpha
    mulsd %xmm1, %xmm0            # xmm0 = alpha * A[i][k]
    
    # Inner loop over j
    xor %r11, %r11        # r11 = j
    
.L_j_loop:
    cmp %r13, %r11
    jge .L_j_done
    
    # B[k][j]
    mov %rcx, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r9, %rax, 8), %xmm2   # xmm2 = B[k][j]
    
    # C[i*nj + j] += alpha * A[i][k] * B[k][j]
    mov %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    
    movsd (%r15, %rax, 8), %xmm3  # xmm3 = C[i][j]
    mulsd %xmm0, %xmm2            # xmm2 = alpha * A[i][k] * B[k][j]
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r15, %rax, 8)
    
    inc %r11
    jmp .L_j_loop
    
.L_j_done:
    inc %rcx
    jmp .L_k_loop
    
.L_k_done:
    inc %r10
    jmp .L_row_loop
    
.L_done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
