.globl gemm

gemm:
    # Arguments (System V AMD64 ABI):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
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
    sub $32, %rsp
    
    # Save arguments
    mov %rdi, %r12           # r12 = ni
    mov %rsi, %r13           # r13 = nj
    mov %rdx, %r14           # r14 = nk
    mov %rcx, %r15           # r15 = C
    movsd %xmm0, -8(%rbp)    # save alpha
    movsd %xmm1, -16(%rbp)   # save beta
    mov %r8, %rbx            # rbx = A
    mov %r9, 8(%rsp)         # save B on stack
    
    xor %r8, %r8             # r8 = i = 0
    
.L_i_loop:
    cmp %r12, %r8            # if (i >= ni) break
    jge .L_i_done
    
    # Scale row i of C by beta
    mov %r8, %rax
    imul %r13, %rax          # rax = i * nj (offset to row i)
    xor %r9, %r9             # r9 = j = 0
    movsd -16(%rbp), %xmm1   # xmm1 = beta
    
.L_j_scale_loop:
    cmp %r13, %r9            # if (j >= nj) break
    jge .L_j_scale_done
    
    mov %rax, %r10
    add %r9, %r10            # r10 = i*nj + j
    movsd (%r15,%r10,8), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r15,%r10,8)
    
    inc %r9
    jmp .L_j_scale_loop
    
.L_j_scale_done:
    
    # Main GEMM loop: for k in [0, nk), for j in [0, nj), C[i*nj+j] += alpha*A[i*nk+k]*B[k*nj+j]
    xor %r9, %r9             # r9 = k = 0
    movsd -8(%rbp), %xmm2    # xmm2 = alpha
    
.L_k_loop:
    cmp %r14, %r9            # if (k >= nk) break
    jge .L_k_done
    
    # Load A[i*nk + k]
    mov %r8, %rax
    imul %r14, %rax
    add %r9, %rax            # rax = i*nk + k
    movsd (%rbx,%rax,8), %xmm0  # xmm0 = A[i*nk + k]
    
    xor %r10, %r10           # r10 = j = 0
    mov 8(%rsp), %r11        # r11 = B
    
.L_j_inner_loop:
    cmp %r13, %r10           # if (j >= nj) break
    jge .L_j_inner_done
    
    # Load B[k*nj + j]
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax           # rax = k*nj + j
    movsd (%r11,%rax,8), %xmm1  # xmm1 = B[k*nj + j]
    
    # Compute alpha * A[i*nk + k] * B[k*nj + j]
    movsd %xmm0, %xmm3       # xmm3 = A[i*nk + k]
    mulsd %xmm1, %xmm3       # xmm3 = A[i*nk + k] * B[k*nj + j]
    mulsd %xmm2, %xmm3       # xmm3 = alpha * A[i*nk + k] * B[k*nj + j]
    
    # Load C[i*nj + j]
    mov %r8, %rax
    imul %r13, %rax
    add %r10, %rax           # rax = i*nj + j
    movsd (%r15,%rax,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r15,%rax,8)
    
    inc %r10
    jmp .L_j_inner_loop
    
.L_j_inner_done:
    inc %r9
    jmp .L_k_loop
    
.L_k_done:
    inc %r8
    jmp .L_i_loop
    
.L_i_done:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
