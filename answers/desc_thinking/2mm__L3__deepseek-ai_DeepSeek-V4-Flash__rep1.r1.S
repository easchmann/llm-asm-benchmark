    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # 16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D
    
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # nl
    
    # Load pointers into registers
    movq %r8, %rbx           # tmp pointer
    movq %r9, %r10           # A pointer
    movq 16(%rbp), %r11      # B pointer
    movq 24(%rbp), %r9       # C pointer
    movq 32(%rbp), %r8       # D pointer
    
    # Step 1: tmp = alpha * (A * B)
    # tmp is ni x nj, initialize to zero
    movq %r12, %rax
    imulq %r13, %rax         # total elements in tmp
    xorps %xmm2, %xmm2
    movq %rax, %rcx
    movq %rbx, %rdx          # save tmp base pointer
    
    # Zero out tmp using SSE (process 4 doubles at a time)
    movq %rcx, %rsi
    shrq $2, %rsi            # number of 4-element chunks
    testq %rsi, %rsi
    jz .L_zero_remainder
.L_zero_vec:
    movups %xmm2, (%rdx)
    addq $32, %rdx
    decq %rsi
    jnz .L_zero_vec
.L_zero_remainder:
    # Handle remaining elements
    movq %rcx, %rsi
    andq $3, %rsi
    testq %rsi, %rsi
    jz .L_zero_done
.L_zero_scalar:
    movsd %xmm2, (%rdx)
    addq $8, %rdx
    decq %rsi
    jnz .L_zero_scalar
.L_zero_done:
    
    # Compute tmp = alpha * (A * B)
    # For each i in ni
    xorq %rdx, %rdx          # i = 0
.L_i_loop:
    # For each j in nj
    xorq %rsi, %rsi          # j = 0
.L_j_loop:
    # Compute sum_k A[i][k] * B[k][j]
    xorps %xmm3, %xmm3       # accumulator
    xorq %rcx, %rcx          # k = 0
    
.L_k_loop:
    # A[i][k] = A[i*nk + k]
    movq %rdx, %rax
    imulq %r14, %rax
    addq %rcx, %rax
    movsd (%r10, %rax, 8), %xmm4
    
    # B[k][j] = B[k*nj + j]
    movq %rcx, %rax
    imulq %r13, %rax
    addq %rsi, %rax
    movsd (%r11, %rax, 8), %xmm5
    
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    
    incq %rcx
    cmpq %r14, %rcx
    jl .L_k_loop
    
    # Multiply by alpha
    mulsd %xmm0, %xmm3
    
    # Store to tmp[i][j]
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rsi, %rax
    movsd %xmm3, (%rbx, %rax, 8)
    
    incq %rsi
    cmpq %r13, %rsi
    jl .L_j_loop
    
    incq %rdx
    cmpq %r12, %rdx
    jl .L_i_loop
    
    # Step 2: D = beta * D + tmp * C
    # tmp is ni x nj, C is nj x nl, D is ni x nl
    
    # For each i in ni
    xorq %rdx, %rdx          # i = 0
.L_i2_loop:
    # For each l in nl
    xorq %rsi, %rsi          # l = 0
.L_l2_loop:
    # Compute D[i][l] index
    movq %rdx, %rax
    imulq %r15, %rax
    addq %rsi, %rax
    movq %rax, %r14          # save index for D
    
    # Load and scale D[i][l] by beta
    movsd (%r8, %rax, 8), %xmm3
    mulsd %xmm1, %xmm3
    
    # Compute sum_j tmp[i][j] * C[j][l]
    xorps %xmm4, %xmm4       # accumulator
    xorq %rcx, %rcx          # j = 0
    
.L_j2_loop:
    # tmp[i][j] = tmp[i*nj + j]
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    movsd (%rbx, %rax, 8), %xmm5
    
    # C[j][l] = C[j*nl + l]
    movq %rcx, %rax
    imulq %r15, %rax
    addq %rsi, %rax
    movsd (%r9, %rax, 8), %xmm6
    
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm4
    
    incq %rcx
    cmpq %r13, %rcx
    jl .L_j2_loop
    
    # Add the sum to beta*D[i][l]
    addsd %xmm4, %xmm3
    
    # Store result to D[i][l]
    movq %r14, %rax
    movsd %xmm3, (%r8, %rax, 8)
    
    incq %rsi
    cmpq %r15, %rsi
    jl .L_l2_loop
    
    incq %rdx
    cmpq %r12, %rdx
    jl .L_i2_loop
    
    # Restore registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size mm2, .-mm2
