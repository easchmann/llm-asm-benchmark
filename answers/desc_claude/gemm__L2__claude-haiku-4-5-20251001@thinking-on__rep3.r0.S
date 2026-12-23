.section .text
.globl gemm

gemm:
    # void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
    # Computes: C = alpha * A * B + beta * C
    #
    # Arguments:
    # rdi = ni (number of rows in A and C)
    # rsi = nj (number of columns in B and C)
    # rdx = nk (number of columns in A and rows in B)
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = *C (ni x nj matrix, updated in-place)
    # r8 = *A (ni x nk matrix, input)
    # r9 = *B (nk x nj matrix, input)
    
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    
    xor %r12, %r12      # i = 0 (row of A and C)
    
.outer_loop:
    cmp %r12, %rdi      # if i >= ni?
    jle .exit
    
    xor %r13, %r13      # j = 0 (column of B and C)
    
.middle_loop:
    cmp %r13, %rsi      # if j >= nj?
    jle .next_i
    
    # Calculate index for C[i*nj + j]
    mov %r12, %rax
    imul %rsi, %rax     # rax = i * nj
    add %r13, %rax      # rax = i*nj + j
    
    # Load C[i,j]
    movsd (%rcx, %rax, 8), %xmm2
    
    # Multiply by beta
    mulsd %xmm1, %xmm2
    
    # Compute the inner product A[i, :] dot B[:, j]
    xor %r14, %r14      # k = 0
    xorpd %xmm3, %xmm3  # accumulator = 0
    
.inner_loop:
    cmp %r14, %rdx      # if k >= nk?
    jle .inner_done
    
    # Load A[i*nk + k]
    mov %r12, %rax
    imul %rdx, %rax     # rax = i * nk
    add %r14, %rax      # rax = i*nk + k
    movsd (%r8, %rax, 8), %xmm4
    
    # Load B[k*nj + j]
    mov %r14, %rax
    imul %rsi, %rax     # rax = k * nj
    add %r13, %rax      # rax = k*nj + j
    movsd (%r9, %rax, 8), %xmm5
    
    # Multiply A[i,k] * B[k,j]
    mulsd %xmm5, %xmm4
    
    # Add to accumulator
    addsd %xmm4, %xmm3
    
    inc %r14
    jmp .inner_loop
    
.inner_done:
    # Multiply accumulator by alpha
    mulsd %xmm0, %xmm3
    
    # Add beta*C[i,j] and alpha*sum
    addsd %xmm3, %xmm2
    
    # Store result back to C[i*nj + j]
    mov %r12, %rax
    imul %rsi, %rax
    add %r13, %rax
    movsd %xmm2, (%rcx, %rax, 8)
    
    inc %r13
    jmp .middle_loop
    
.next_i:
    inc %r12
    jmp .outer_loop
    
.exit:
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
