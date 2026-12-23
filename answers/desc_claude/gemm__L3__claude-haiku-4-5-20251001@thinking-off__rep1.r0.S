.global gemm

gemm:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    # Save parameters
    mov %rdi, %r12       # r12 = ni
    mov %rsi, %r13      # r13 = nj
    mov %rdx, %r14      # r14 = nk
    mov %rcx, %r15      # r15 = C
    movsd %xmm0, -8(%rbp)   # Save alpha
    
    # Check for zero dimensions
    test %r12, %r12
    jz .gemm_done
    test %r13, %r13
    jz .gemm_done
    test %r14, %r14
    jz .gemm_done
    
    # rsi will hold beta for later use
    movsd %xmm1, %xmm2
    
    xor %r10, %r10      # i = 0
    
.gemm_i_loop:
    cmp %r12, %r10
    jge .gemm_done
    
    xor %r11, %r11      # j = 0
    
.gemm_j_loop:
    cmp %r13, %r11
    jge .gemm_i_next
    
    # Compute C[i][j] += alpha * (A[i,:] . B[:,j])
    # First, compute A[i,:] . B[:,j]
    pxor %xmm3, %xmm3   # accumulator = 0
    
    xor %rbx, %rbx      # k = 0
    
.gemm_k_loop:
    cmp %r14, %rbx
    jge .gemm_k_done
    
    # A[i][k] is at A + (i*nk + k)*8
    # B[k][j] is at B + (k*nj + j)*8
    
    mov %r10, %rax
    imul %r14, %rax     # i * nk
    add %rbx, %rax      # i * nk + k
    movsd (0)(%r8,%rax,8), %xmm4  # A[i][k]
    
    mov %rbx, %rax
    imul %r13, %rax     # k * nj
    add %r11, %rax      # k * nj + j
    movsd (0)(%r9,%rax,8), %xmm5  # B[k][j]
    
    mulsd %xmm5, %xmm4  # A[i][k] * B[k][j]
    addsd %xmm4, %xmm3  # accumulator += result
    
    inc %rbx
    jmp .gemm_k_loop
    
.gemm_k_done:
    # xmm3 now contains A[i,:] . B[:,j]
    # Scale by alpha
    movsd -8(%rbp), %xmm0
    mulsd %xmm0, %xmm3
    
    # C[i][j] is at C + (i*nj + j)*8
    mov %r10, %rax
    imul %r13, %rax     # i * nj
    add %r11, %rax      # i * nj + j
    
    # Scale C[i][j] by beta and add alpha*product
    movsd (0)(%r15,%rax,8), %xmm4  # C[i][j]
    mulsd %xmm2, %xmm4             # beta * C[i][j]
    addsd %xmm3, %xmm4             # result + alpha*product
    
    movsd %xmm4, (0)(%r15,%rax,8)  # Store back to C[i][j]
    
    inc %r11
    jmp .gemm_j_loop
    
.gemm_i_next:
    inc %r10
    jmp .gemm_i_loop
    
.gemm_done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
