    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Arguments:
    #   rdi = m
    #   rsi = n
    #   rdx = A   (n x m matrix, row-major)
    #   rcx = s   (output, length m)
    #   r8  = q   (output, length n)
    #   r9  = p   (input, length m)
    #   8(%rbp) = r (input, length n)
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp
    
    movq %rdi, %r12          # m
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # s
    movq %r8, %rbx           # q
    movq 16(%rbp), %r10      # r
    
    # Initialize s and q to zero
    vxorps %ymm0, %ymm0, %ymm0
    movq %r15, %rdi
    movq %r12, %rcx
    shrq $3, %rcx
    rep stosq
    # Handle leftover elements for s
    movq %r12, %rcx
    andq $7, %rcx
    testq %rcx, %rcx
    jz .s_init_done
.s_init_loop:
    decq %rcx
    movq $0, 0(%r15,%rcx,8)
    testq %rcx, %rcx
    jnz .s_init_loop
.s_init_done:
    
    movq %rbx, %rdi
    movq %r13, %rcx
    shrq $3, %rcx
    rep stosq
    movq %r13, %rcx
    andq $7, %rcx
    testq %rcx, %rcx
    jz .q_init_done
.q_init_loop:
    decq %rcx
    movq $0, 0(%rbx,%rcx,8)
    testq %rcx, %rcx
    jnz .q_init_loop
.q_init_done:
    
    # q = A * p
    # For each row i in [0, n), compute sum_j A[i*m+j] * p[j]
    xorq %r11, %r11          # i = 0
q_loop:
    cmp %r13, %r11
    jge q_done
    # Compute dot product for row i
    vxorps %ymm1, %ymm1, %ymm1       # accumulator
    xorq %rcx, %rcx          # j = 0
    movq %r11, %rax
    imulq %r12, %rax         # i*m
q_inner:
    cmp %r12, %rcx
    jge q_inner_done
    # Vectorized dot product using 4 doubles at a time
    movq %r12, %rsi
    subq %rcx, %rsi          # remaining elements
    cmpq $4, %rsi
    jl q_scalar
    vmovupd (%r14,%rax,8), %ymm2       # A[i*m+j..j+3]
    vmovupd (%r9,%rcx,8), %ymm3        # p[j..j+3]
    vfmadd231pd %ymm3, %ymm2, %ymm1
    addq $4, %rcx
    addq $4, %rax
    jmp q_inner
q_scalar:
    testq %rcx, %rcx
    jz q_inner_done
    movsd (%r14,%rax,8), %xmm2
    mulsd (%r9,%rcx,8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rcx
    incq %rax
    jmp q_inner
q_inner_done:
    # Reduce accumulator to scalar
    vextractf128 $1, %ymm1, %xmm4
    vaddpd %xmm4, %xmm1, %xmm1
    vshufpd $1, %xmm1, %xmm1, %xmm4
    vaddpd %xmm4, %xmm1, %xmm1
    vmovsd %xmm1, (%rbx,%r11,8)        # q[i] = result
    incq %r11
    jmp q_loop
q_done:
    
    # s = A^T * r
    # For each column j in [0, m), compute sum_i A[i*m+j] * r[i]
    xorq %r11, %r11          # j = 0
s_loop:
    cmp %r12, %r11
    jge s_done
    vxorps %ymm1, %ymm1, %ymm1       # accumulator
    xorq %rcx, %rcx          # i = 0
s_inner:
    cmp %r13, %rcx
    jge s_inner_done
    # Vectorized using 4 rows at a time
    movq %r13, %rsi
    subq %rcx, %rsi
    cmpq $4, %rsi
    jl s_scalar
    # Compute index = i*m + j
    movq %rcx, %rax
    imulq %r12, %rax
    addq %r11, %rax          # A[i*m+j]
    vmovupd (%r14,%rax,8), %ymm2       # A[i*m+j..i*m+j+3]
    vmovupd (%r10,%rcx,8), %ymm3       # r[i..i+3]
    vfmadd231pd %ymm3, %ymm2, %ymm1
    addq $4, %rcx
    jmp s_inner
s_scalar:
    testq %rcx, %rcx
    jz s_inner_done
    movq %rcx, %rax
    imulq %r12, %rax
    addq %r11, %rax
    movsd (%r14,%rax,8), %xmm2
    mulsd (%r10,%rcx,8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rcx
    jmp s_inner
s_inner_done:
    vextractf128 $1, %ymm1, %xmm4
    vaddpd %xmm4, %xmm1, %xmm1
    vshufpd $1, %xmm1, %xmm1, %xmm4
    vaddpd %xmm4, %xmm1, %xmm1
    vmovsd %xmm1, (%r15,%r11,8)        # s[j] = result
    incq %r11
    jmp s_loop
s_done:
    
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size bicg, .-bicg
