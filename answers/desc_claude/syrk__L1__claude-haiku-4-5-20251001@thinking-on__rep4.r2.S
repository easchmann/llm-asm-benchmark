.globl syrk
syrk:
    # Arguments:
    # %rdi = n, %rsi = m, %xmm0 = alpha, %xmm1 = beta, %rdx = C, %rcx = A
    
    pushq %rbx
    pushq %r12
    pushq %r13
    
    movq %rdi, %r8        # r8 = n
    movq %rsi, %r9        # r9 = m
    
    xorq %r10, %r10       # i = 0
    
.loop_i:
    cmpq %r10, %r8
    jle .done
    
    xorq %r11, %r11       # j = 0
    
.loop_j:
    cmpq %r10, %r11
    jg .next_i
    
    # Compute pointers to A[i*m] and A[j*m]
    movq %r10, %rax
    imulq %r9, %rax
    leaq (%rcx, %rax, 8), %r12  # r12 = &A[i*m]
    
    movq %r11, %rax
    imulq %r9, %rax
    leaq (%rcx, %rax, 8), %r13  # r13 = &A[j*m]
    
    # Compute dot product: sum_k A[i*m+k] * A[j*m+k]
    vpxor %ymm2, %ymm2, %ymm2  # sum = 0
    
    xorq %rax, %rax        # k = 0
    movq %r9, %rbx
    shrq $2, %rbx          # rbx = m / 4 (number of 4-element chunks)
    
    testq %rbx, %rbx
    jz .remainder
    
.loop_k_vec:
    vmovupd (%r12, %rax, 8), %ymm3  # Load 4 doubles from A[i]
    vmovupd (%r13, %rax, 8), %ymm4  # Load 4 doubles from A[j]
    vmulpd %ymm4, %ymm3, %ymm3      # Multiply element-wise
    vaddpd %ymm3, %ymm2, %ymm2      # Accumulate products
    
    addq $4, %rax
    decq %rbx
    jnz .loop_k_vec
    
.remainder:
    movq %r9, %rbx
    andq $3, %rbx          # rbx = m % 4 (remaining elements)
    
.loop_k_scalar:
    testq %rbx, %rbx
    jz .end_k
    
    movsd (%r12, %rax, 8), %xmm3
    movsd (%r13, %rax, 8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    decq %rbx
    incq %rax
    jmp .loop_k_scalar
    
.end_k:
    # Reduce ymm2 (4 doubles) to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm3  # Extract upper 128 bits
    addpd %xmm3, %xmm2             # Add: [a+c, b+d]
    movhlps %xmm2, %xmm3           # Extract high double
    addsd %xmm3, %xmm2             # Final sum
    
    # Calculate C[i][j] index
    movq %r10, %rax
    imulq %r8, %rax
    addq %r11, %rax
    
    # Load C[i][j]
    movsd (%rdx, %rax, 8), %xmm3
    
    # Compute: beta * C[i][j] + alpha * sum
    mulsd %xmm1, %xmm3
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm3
    
    # Store C[i][j]
    movsd %xmm3, (%rdx, %rax, 8)
    
    incq %r11
    jmp .loop_j
    
.next_i:
    incq %r10
    jmp .loop_i
    
.done:
    popq %r13
    popq %r12
    popq %rbx
    retq
