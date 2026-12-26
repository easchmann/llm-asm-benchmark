    .text
    .globl syrk
    .type syrk, @function
syrk:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11
    pushq %r10
    
    # Setup stack space for alpha, beta, and A_row_i pointer
    subq $32, %rsp
    # [rsp+0]  = alpha
    # [rsp+8]  = beta
    # [rsp+16] = A_row_i pointer
    # [rsp+24] = C_row_i pointer
    
    movq %rdi, %r12       # r12 = n
    movq %rsi, %r13       # r13 = m
    movq %r8, %r14        # r14 = C
    movq %r9, %r15        # r15 = A
    
    # Store alpha and beta
    movsd %xmm0, 0(%rsp)  # alpha
    movsd %xmm1, 8(%rsp)  # beta
    
    xorq %rbx, %rbx       # i = 0
    
    .Louter_loop:
    # Compute A_row_i = A + i*m
    imulq %r13, %rbx, %rax
    leaq (%r15,%rax), %rax
    movq %rax, 16(%rsp)   # Store A_row_i pointer
    
    # Compute C_row_i = C + i*n
    imulq %r12, %rbx, %rax
    leaq (%r14,%rax), %rax
    movq %rax, 24(%rsp)   # Store C_row_i pointer
    
    xorq %r11, %r11       # j = 0
    
    .Lmid_loop:
    # Compute A_row_j = A + j*m
    imulq %r13, %r11, %rax
    leaq (%r15,%rax), %r10  # r10 = &A[j][0]
    
    # Load A_row_i pointer from stack
    movq 16(%rsp), %rax     # rax = &A[i][0]
    
    # Dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    xorpd %xmm0, %xmm0
    xorpd %xmm1, %xmm1
    xorpd %xmm2, %xmm2
    xorpd %xmm3, %xmm3
    
    xorq %rcx, %rcx         # k = 0
    movq %r13, %r8          # r8 = m (loop bound)
    
    .Linner_loop:
    movsd (%rax,%rcx,8), %xmm4
    movsd (%r10,%rcx,8), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm0
    
    addq $1, %rcx
    cmpq %r8, %rcx
    jl .Linner_loop
    
    # Compute C[i][j] = alpha * dot + beta * C[i][j]
    # Load C_row_i pointer
    movq 24(%rsp), %r8      # r8 = &C[i][0]
    
    # Address of C[i][j] = C_row_i + j*8
    # We need to compute: r8 + r11*8
    # Since r11 is the index, we can use: leaq (%r8,%r11,8), %r8
    leaq (%r8,%r11,8), %r8 # r8 = &C[i][j]
    
    movsd (%r8), %xmm4      # xmm4 = C[i][j]
    
    # alpha * dot
    movsd 0(%rsp), %xmm5    # xmm5 = alpha
    mulsd %xmm0, %xmm5      # xmm5 = alpha * dot
    
    # beta * C[i][j]
    movsd 8(%rsp), %xmm6    # xmm6 = beta
    mulsd %xmm4, %xmm6      # xmm6 = beta * C[i][j]
    
    # Sum
    addsd %xmm6, %xmm5      # xmm5 = alpha*dot + beta*C[i][j]
    movsd %xmm5, (%r8)      # Store back to C[i][j]
    
    incq %r11
    cmpq %rbx, %r11
    jle .Lmid_loop
    
    incq %rbx
    cmpq %r12, %rbx
    jl .Louter_loop
    
    # Epilogue
    addq $32, %rsp
    popq %r10
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size syrk, .-syrk
