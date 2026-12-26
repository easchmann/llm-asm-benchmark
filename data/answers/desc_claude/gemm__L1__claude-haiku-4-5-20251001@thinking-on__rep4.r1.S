.text
.globl gemm

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# rdi = ni, rsi = nj, rdx = nk
# xmm0 = alpha, xmm1 = beta
# rcx = C, r8 = A, r9 = B

gemm:
    # Check for empty matrix
    test %rdi, %rdi
    jz .Lexit
    test %rsi, %rsi
    jz .Lexit
    
    # Save registers and parameters
    push %rbx
    push %r12
    push %r13
    sub $24, %rsp
    
    # Save A and B pointers, and alpha value
    mov %r8, 0(%rsp)       # A pointer
    mov %r9, 8(%rsp)       # B pointer
    movsd %xmm0, 16(%rsp)  # alpha
    
    # Check if nk == 0 (skip main computation)
    test %rdx, %rdx
    jz .Lscale_only
    
    # Main computation when nk != 0
    xor %r12, %r12         # i = 0
    
.Li_loop:
    cmp %r12, %rdi
    jge .Lexit
    
    # Phase 1: Scale C[i][*] by beta
    xor %rbx, %rbx         # j = 0
    
.Lbeta_scale_loop:
    cmp %rbx, %rsi
    jge .Lbeta_scale_done
    
    # Compute offset for C[i][j] = (i*nj + j) * 8
    mov %r12, %r13
    imul %rsi, %r13        # r13 = i * nj
    add %rbx, %r13         # r13 = i * nj + j
    shl $3, %r13           # r13 *= 8 (convert to byte offset)
    
    movsd (%rcx, %r13), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rcx, %r13)
    
    inc %rbx
    jmp .Lbeta_scale_loop
    
.Lbeta_scale_done:
    # Phase 2: K loop
    xor %r10, %r10         # k = 0
    
.Lk_loop:
    cmp %r10, %rdx
    jge .Lk_loop_done
    
    # Load A[i][k] and compute alpha * A[i][k]
    mov %r12, %r13
    imul %rdx, %r13        # r13 = i * nk
    add %r10, %r13         # r13 = i * nk + k
    shl $3, %r13           # r13 *= 8
    
    mov 0(%rsp), %rax      # Load A pointer
    movsd (%rax, %r13), %xmm2
    mulsd 16(%rsp), %xmm2  # xmm2 = alpha * A[i][k]
    
    # Inner J loop
    xor %rbx, %rbx         # j = 0
    
.Lj_loop:
    cmp %rbx, %rsi
    jge .Lj_loop_done
    
    # Compute C[i][j] offset: (i*nj + j) * 8
    mov %r12, %r13
    imul %rsi, %r13
    add %rbx, %r13
    shl $3, %r13
    
    # Compute B[k][j] offset: (k*nj + j) * 8
    mov %r10, %rax
    imul %rsi, %rax
    add %rbx, %rax
    shl $3, %rax
    
    # Load B[k][j], multiply by alpha*A[i][k], add to C[i][j]
    mov 8(%rsp), %r11      # Load B pointer
    movsd (%r11, %rax), %xmm3
    mulsd %xmm2, %xmm3     # xmm3 = alpha * A[i][k] * B[k][j]
    movsd (%rcx, %r13), %xmm4  # Load C[i][j]
    addsd %xmm3, %xmm4         # Add to it
    movsd %xmm4, (%rcx, %r13)  # Store back
    
    inc %rbx
    jmp .Lj_loop
    
.Lj_loop_done:
    inc %r10
    jmp .Lk_loop
    
.Lk_loop_done:
    inc %r12
    jmp .Li_loop
    
.Lscale_only:
    # When nk == 0, just scale C by beta
    xor %r12, %r12         # i = 0
    
.Lso_i_loop:
    cmp %r12, %rdi
    jge .Lexit
    
    xor %rbx, %rbx         # j = 0
    
.Lso_j_loop:
    cmp %rbx, %rsi
    jge .Lso_j_loop_done
    
    mov %r12, %r13
    imul %rsi, %r13
    add %rbx, %r13
    shl $3, %r13
    
    movsd (%rcx, %r13), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rcx, %r13)
    
    inc %rbx
    jmp .Lso_j_loop
    
.Lso_j_loop_done:
    inc %r12
    jmp .Lso_i_loop
    
.Lexit:
    add $24, %rsp
    pop %r13
    pop %r12
    pop %rbx
    ret
