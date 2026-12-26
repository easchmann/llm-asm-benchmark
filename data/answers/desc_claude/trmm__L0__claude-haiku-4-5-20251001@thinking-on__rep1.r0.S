.globl trmm
trmm:
    # Arguments (System V x86-64 ABI):
    # rdi = m (long)
    # rsi = n (long)  
    # xmm0 = alpha (double)
    # rdx = A (const double *)
    # rcx = B (double *)
    
    push %rbp
    mov %rsp, %rbp
    sub $8, %rsp            # Space for alpha
    
    push %rbx
    push %r12
    push %r13
    push %r14
    
    movsd %xmm0, -8(%rbp)   # Save alpha
    
    xor %r12, %r12          # i = 0
    
.L_i_loop:
    cmp %rdi, %r12          # if (i >= m)
    jge .L_i_end
    
    xor %r13, %r13          # j = 0
    
.L_j_loop:
    cmp %rsi, %r13          # if (j >= n)
    jge .L_j_end
    
    # Compute index: i*n + j
    mov %r12, %r10
    imul %rsi, %r10         # r10 = i*n
    add %r13, %r10          # r10 = i*n + j
    
    # Load B[i*n + j]
    movsd (%rcx, %r10, 8), %xmm1
    
    # Start inner loop: k = i+1
    lea 1(%r12), %r11       # r11 = i + 1
    
.L_k_loop:
    cmp %rdi, %r11          # if (k >= m)
    jge .L_k_end
    
    # Compute A[k*m + i]
    mov %r11, %r14
    imul %rdi, %r14         # r14 = k*m
    add %r12, %r14          # r14 = k*m + i
    
    # Compute B[k*n + j]
    mov %r11, %rbx
    imul %rsi, %rbx         # rbx = k*n
    add %r13, %rbx          # rbx = k*n + j
    
    # Load A[k*m + i] and B[k*n + j]
    movsd (%rdx, %r14, 8), %xmm2
    movsd (%rcx, %rbx, 8), %xmm3
    
    # B[i*n + j] += A[k*m + i] * B[k*n + j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r11
    jmp .L_k_loop
    
.L_k_end:
    # B[i*n + j] = alpha * B[i*n + j]
    movsd -8(%rbp), %xmm0   # Load alpha
    mulsd %xmm0, %xmm1
    
    # Store result back
    movsd %xmm1, (%rcx, %r10, 8)
    
    inc %r13
    jmp .L_j_loop
    
.L_j_end:
    inc %r12
    jmp .L_i_loop
    
.L_i_end:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
