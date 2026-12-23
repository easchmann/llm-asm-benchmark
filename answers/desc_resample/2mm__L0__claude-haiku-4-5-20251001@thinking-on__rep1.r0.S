.globl mm2
.type mm2, @function
mm2:
    push %rbp
    mov %rsp, %rbp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save alpha and beta in xmm6 and xmm7
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    
    # Save parameters in registers
    mov %rdi, %r12          # ni
    mov %rsi, %r13          # nj
    mov %rdx, %r14          # nk
    mov %rcx, %r15          # nl
    mov %r8, %rbx           # tmp
    mov %r9, %r10           # A
    mov 16(%rbp), %r11      # B (from stack)
    
    # First loop: compute tmp = alpha * A * B
    xor %rax, %rax          # i = 0
L1_i:
    cmp %r12, %rax
    jge L1_i_end
    
    xor %rcx, %rcx          # j = 0
L1_j:
    cmp %r13, %rcx
    jge L1_j_end
    
    pxor %xmm2, %xmm2       # sum = 0.0
    xor %rdx, %rdx          # k = 0
    
L1_k:
    cmp %r14, %rdx
    jge L1_k_end
    
    # Compute A[i * nk + k]
    mov %rax, %r9
    imul %r14, %r9          # i * nk
    add %rdx, %r9           # i * nk + k
    movsd (%r10, %r9, 8), %xmm3    # A[i*nk+k]
    
    # Compute B[k * nj + j]
    mov %rdx, %r9
    imul %r13, %r9          # k * nj
    add %rcx, %r9           # k * nj + j
    movsd (%r11, %r9, 8), %xmm4    # B[k*nj+j]
    
    # sum += alpha * A[i*nk+k] * B[k*nj+j]
    mulsd %xmm3, %xmm4
    mulsd %xmm6, %xmm4      # multiply by alpha
    addsd %xmm4, %xmm2
    
    inc %rdx
    jmp L1_k
    
L1_k_end:
    # Store tmp[i * nj + j] = sum
    mov %rax, %r9
    imul %r13, %r9          # i * nj
    add %rcx, %r9           # i * nj + j
    movsd %xmm2, (%rbx, %r9, 8)
    
    inc %rcx
    jmp L1_j
    
L1_j_end:
    inc %rax
    jmp L1_i
    
L1_i_end:
    # Second loop: D = beta * D + tmp * C
    mov 24(%rbp), %r9       # C (from stack)
    mov 32(%rbp), %r8       # D (from stack)
    
    xor %rax, %rax          # i = 0
L2_i:
    cmp %r12, %rax
    jge L2_i_end
    
    xor %rcx, %rcx          # j = 0
L2_j:
    cmp %r15, %rcx
    jge L2_j_end
    
    # D[i * nl + j] *= beta
    mov %rax, %rdx
    imul %r15, %rdx         # i * nl
    add %rcx, %rdx          # i * nl + j
    
    movsd (%r8, %rdx, 8), %xmm3
    mulsd %xmm7, %xmm3      # multiply by beta
    
    # Inner loop: D[i*nl+j] += tmp[i*nj+k] * C[k*nl+j]
    xor %r10, %r10          # k = 0
L2_k:
    cmp %r13, %r10
    jge L2_k_end
    
    # Compute tmp[i * nj + k]
    mov %rax, %r11
    imul %r13, %r11         # i * nj
    add %r10, %r11          # i * nj + k
    movsd (%rbx, %r11, 8), %xmm4
    
    # Compute C[k * nl + j]
    mov %r10, %r11
    imul %r15, %r11         # k * nl
    add %rcx, %r11          # k * nl + j
    movsd (%r9, %r11, 8), %xmm5
    
    # D[i*nl+j] += tmp[i*nj+k] * C[k*nl+j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %r10
    jmp L2_k
    
L2_k_end:
    # Store updated D[i*nl+j]
    mov %rax, %rdx
    imul %r15, %rdx         # i * nl
    add %rcx, %rdx          # i * nl + j
    movsd %xmm3, (%r8, %rdx, 8)
    
    inc %rcx
    jmp L2_j
    
L2_j_end:
    inc %rax
    jmp L2_i
    
L2_i_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
