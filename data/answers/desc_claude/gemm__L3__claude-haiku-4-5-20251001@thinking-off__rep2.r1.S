.globl gemm
.align 16
gemm:
    # Arguments (System V AMD64 ABI):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = C (6th integer arg)
    # r8 = A (7th arg on stack)
    # r9 = B (8th arg on stack)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp            # Align stack to 16 bytes and space for locals
    
    # Arguments are in:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B
    
    mov %rdi, %r12           # r12 = ni
    mov %rsi, %r13           # r13 = nj
    mov %rdx, %r14           # r14 = nk
    movsd %xmm0, -8(%rbp)    # Store alpha
    movsd %xmm1, -16(%rbp)   # Store beta
    
    mov %rcx, %r15           # r15 = C pointer
    mov %r8, %rbx            # rbx = A pointer
    mov %r9, %r10            # r10 = B pointer
    
    xor %r11, %r11           # r11 = i (row counter)
    
.L_i_loop:
    cmp %r11, %r12
    jle .L_done
    
    xor %rcx, %rcx           # rcx = j (column counter)
    
.L_j_loop:
    cmp %rcx, %r13
    jle .L_i_loop_next
    
    # Load and scale C[i*nj + j] by beta
    mov %r11, %rax
    imul %r13, %rax
    add %rcx, %rax           # rax = i*nj + j
    
    movsd (%r15, %rax, 8), %xmm2   # xmm2 = C[i*nj + j]
    movsd -16(%rbp), %xmm3         # xmm3 = beta
    mulsd %xmm3, %xmm2             # xmm2 *= beta
    
    # Initialize dot product accumulator
    xorpd %xmm4, %xmm4             # xmm4 = 0
    
    xor %rdx, %rdx           # rdx = k (inner loop counter)
    
.L_k_loop:
    cmp %rdx, %r14
    jle .L_k_loop_end
    
    # Load A[i*nk + k]
    mov %r11, %rax
    imul %r14, %rax
    add %rdx, %rax
    movsd (%rbx, %rax, 8), %xmm5   # xmm5 = A[i*nk + k]
    
    # Load B[k*nj + j]
    mov %rdx, %rax
    imul %r13, %rax
    add %rcx, %rax
    movsd (%r10, %rax, 8), %xmm6   # xmm6 = B[k*nj + j]
    
    # Multiply and accumulate
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    inc %rdx
    jmp .L_k_loop
    
.L_k_loop_end:
    # Scale dot product by alpha
    movsd -8(%rbp), %xmm3          # xmm3 = alpha
    mulsd %xmm3, %xmm4
    
    # Add to beta-scaled C value
    addsd %xmm4, %xmm2
    
    # Store back to C[i*nj + j]
    mov %r11, %rax
    imul %r13, %rax
    add %rcx, %rax
    movsd %xmm2, (%r15, %rax, 8)
    
    inc %rcx
    jmp .L_j_loop
    
.L_i_loop_next:
    inc %r11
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
