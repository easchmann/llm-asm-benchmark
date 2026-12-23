.globl gemm
.section .text

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# rdi = ni, rsi = nj, rdx = nk
# xmm0 = alpha, xmm1 = beta
# rcx = C, r8 = A, r9 = B

gemm:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # ni in rdi, nj in rsi, nk in rdx
    # alpha in xmm0, beta in xmm1
    # C in rcx, A in r8, B in r9
    
    # Handle edge case: if any dimension is 0, return
    test %rdi, %rdi
    jz .Lend
    test %rsi, %rsi
    jz .Lend
    test %rdx, %rdx
    jz .Lend_beta_only
    
    # Save beta to xmm2 for later use
    movsd %xmm1, %xmm2
    
    # Loop over rows of C (i from 0 to ni-1)
    xor %r12, %r12          # i = 0
    
.Louter:
    cmp %r12, %rdi
    jle .Lend
    
    # Loop over columns of C (j from 0 to nj-1)
    xor %r13, %r13          # j = 0
    
.Lmiddle:
    cmp %r13, %rsi
    jle .Lnext_i
    
    # Compute C[i][j] = beta * C[i][j] + alpha * sum(A[i][k] * B[k][j])
    # Calculate C index: i * nj + j
    mov %r12, %rax
    imul %rsi, %rax
    add %r13, %rax
    
    # Load C[i][j]
    movsd (%rcx,%rax,8), %xmm3
    
    # Scale by beta
    mulsd %xmm2, %xmm3
    
    # Initialize accumulator for dot product
    xorpd %xmm4, %xmm4      # sum = 0
    
    # Loop over k (0 to nk-1)
    xor %r14, %r14          # k = 0
    
.Linner:
    cmp %r14, %rdx
    jle .Lend_inner
    
    # A[i][k] at index i*nk + k
    mov %r12, %rax
    imul %rdx, %rax
    add %r14, %rax
    movsd (%r8,%rax,8), %xmm5
    
    # B[k][j] at index k*nj + j
    mov %r14, %rax
    imul %rsi, %rax
    add %r13, %rax
    movsd (%r9,%rax,8), %xmm6
    
    # Accumulate A[i][k] * B[k][j]
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    inc %r14
    jmp .Linner
    
.Lend_inner:
    # Scale accumulator by alpha
    mulsd %xmm0, %xmm4
    
    # Add to scaled C[i][j]
    addsd %xmm4, %xmm3
    
    # Store result back to C[i][j]
    mov %r12, %rax
    imul %rsi, %rax
    add %r13, %rax
    movsd %xmm3, (%rcx,%rax,8)
    
    inc %r13
    jmp .Lmiddle
    
.Lnext_i:
    inc %r12
    jmp .Louter
    
.Lend_beta_only:
    # If nk is 0, just scale C by beta
    xor %r12, %r12          # i = 0
    
.Louter_beta:
    cmp %r12, %rdi
    jle .Lend
    
    xor %r13, %r13          # j = 0
    
.Lmiddle_beta:
    cmp %r13, %rsi
    jle .Lnext_i_beta
    
    mov %r12, %rax
    imul %rsi, %rax
    add %r13, %rax
    
    movsd (%rcx,%rax,8), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rcx,%rax,8)
    
    inc %r13
    jmp .Lmiddle_beta
    
.Lnext_i_beta:
    inc %r12
    jmp .Louter_beta
    
.Lend:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
