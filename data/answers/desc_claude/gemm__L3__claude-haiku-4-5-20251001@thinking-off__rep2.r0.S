.globl gemm
.align 16
gemm:
    # Arguments (System V AMD64 ABI):
    # rdi = ni (number of rows in A and C)
    # rsi = nj (number of columns in B and C)
    # rdx = nk (number of columns in A, rows in B)
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = C (pointer)
    # r8 = A (pointer)
    # r9 = B (pointer)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Store arguments in callee-saved registers
    mov %rdi, %r12          # r12 = ni
    mov %rsi, %r13          # r13 = nj
    mov %rdx, %r14          # r14 = nk
    movsd %xmm0, -8(%rsp)   # Store alpha on stack
    movsd %xmm1, -16(%rsp)  # Store beta on stack
    sub $16, %rsp
    
    mov %rcx, %r15          # r15 = C
    mov %r8, %rbx           # rbx = A
    
    # r9 already contains B
    
    xor %r10, %r10          # r10 = i (row counter for C/A)
    
.L_i_loop:
    cmp %r10, %r12
    jle .L_done
    
    xor %r11, %r11          # r11 = j (column counter for C/B)
    
.L_j_loop:
    cmp %r11, %r13
    jle .L_i_loop_next
    
    # Compute C[i*nj + j]
    # First, apply beta: C[i*nj + j] *= beta
    mov %r10, %rax
    imul %r13, %rax         # rax = i * nj
    add %r11, %rax          # rax = i * nj + j
    
    movsd (%r15, %rax, 8), %xmm2  # xmm2 = C[i*nj + j]
    movsd -16(%rsp), %xmm3        # xmm3 = beta
    mulsd %xmm3, %xmm2             # xmm2 *= beta
    
    # Now compute dot product: A[i*nk + k] * B[k*nj + j] for k = 0..nk-1
    xorpd %xmm4, %xmm4             # xmm4 = 0 (accumulator for dot product)
    
    xor %rcx, %rcx                  # rcx = k (inner loop counter)
    
.L_k_loop:
    cmp %rcx, %r14
    jle .L_k_loop_end
    
    # Load A[i*nk + k]
    mov %r10, %rax
    imul %r14, %rax         # rax = i * nk
    add %rcx, %rax          # rax = i * nk + k
    movsd (%rbx, %rax, 8), %xmm5  # xmm5 = A[i*nk + k]
    
    # Load B[k*nj + j]
    mov %rcx, %rax
    imul %r13, %rax         # rax = k * nj
    add %r11, %rax          # rax = k * nj + j
    movsd (%r9, %rax, 8), %xmm6   # xmm6 = B[k*nj + j]
    
    # Multiply and accumulate
    mulsd %xmm6, %xmm5             # xmm5 = A[i*nk + k] * B[k*nj + j]
    addsd %xmm5, %xmm4             # xmm4 += xmm5
    
    inc %rcx
    jmp .L_k_loop
    
.L_k_loop_end:
    # xmm4 now contains the dot product
    # Scale by alpha
    movsd -8(%rsp), %xmm3          # xmm3 = alpha
    mulsd %xmm3, %xmm4             # xmm4 *= alpha
    
    # Add to beta-scaled C value
    addsd %xmm4, %xmm2             # xmm2 += xmm4
    
    # Store back to C[i*nj + j]
    mov %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd %xmm2, (%r15, %rax, 8)
    
    inc %r11
    jmp .L_j_loop
    
.L_i_loop_next:
    inc %r10
    jmp .L_i_loop
    
.L_done:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
