.globl gemm
gemm:
    # Arguments (System V AMD64 calling convention):
    # rdi = ni (rows of A and C)
    # rsi = nj (columns of B and C)
    # rdx = nk (columns of A, rows of B)
    # xmm0 = alpha (scale for A*B)
    # xmm1 = beta (scale for C)
    # rcx = C (output matrix)
    # r8 = A (input matrix)
    # r9 = B (input matrix)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Quick exit if any dimension is non-positive
    test %rdi, %rdi
    jle .Ldone
    test %rsi, %rsi
    jle .Ldone
    test %rdx, %rdx
    jle .Ldone
    
    # Outer loop: iterate over rows of C (i = 0 to ni-1)
    xor %r10, %r10
    
.Li:
    cmp %rdi, %r10
    jge .Ldone
    
    # Compute byte offsets for row i
    # r11 = i * nk * 8 (byte offset in A for row i)
    mov %r10, %r11
    imul %rdx, %r11
    shl $3, %r11
    
    # r12 = i * nj * 8 (byte offset in C for row i)
    mov %r10, %r12
    imul %rsi, %r12
    shl $3, %r12
    
    # Middle loop: iterate over columns of C (j = 0 to nj-1)
    xor %r13, %r13
    
.Lj:
    cmp %rsi, %r13
    jge .Lj_end
    
    # Initialize accumulator for dot product
    xorpd %xmm2, %xmm2
    
    # Inner loop: compute dot product (k = 0 to nk-1)
    xor %r14, %r14
    
.Lk:
    cmp %rdx, %r14
    jge .Lk_end
    
    # Load A[i*nk + k] from address A + i*nk*8 + k*8
    lea (%r8, %r11), %rax
    movsd (%rax, %r14, 8), %xmm3
    
    # Load B[k*nj + j] from address B + k*nj*8 + j*8
    mov %r14, %rbx
    imul %rsi, %rbx
    shl $3, %rbx
    add %r9, %rbx
    movsd (%rbx, %r13, 8), %xmm4
    
    # Accumulate: sum += A[i][k] * B[k][j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r14
    jmp .Lk
    
.Lk_end:
    # Compute C[i*nj + j] = beta * C[i*nj + j] + alpha * sum
    
    # Load C[i*nj + j] from address C + i*nj*8 + j*8
    lea (%rcx, %r12), %rax
    movsd (%rax, %r13, 8), %xmm3
    
    # Compute result: beta * C[i*nj + j]
    mulsd %xmm1, %xmm3
    
    # Add alpha * sum
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    addsd %xmm4, %xmm3
    
    # Store result back to C[i*nj + j]
    movsd %xmm3, (%rax, %r13, 8)
    
    inc %r13
    jmp .Lj
    
.Lj_end:
    inc %r10
    jmp .Li
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
