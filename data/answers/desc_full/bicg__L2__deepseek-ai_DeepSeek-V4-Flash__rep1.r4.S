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
    #   16(%rbp) = r (input, length n)

    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save arguments
    movq %rdi, %r12          # m
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # s
    movq %r8, %rbx           # q
    movq 16(%rbp), %r10      # r
    
    # ============ Compute q = A * p ============
    xorq %r11, %r11          # i = 0
    
q_loop:
    cmp %r13, %r11
    jge q_done
    
    movq %r11, %rax
    imulq %r12, %rax         # rax = i*m
    
    vxorpd %ymm1, %ymm1, %ymm1       # vector accumulator
    vxorpd %xmm0, %xmm0, %xmm0       # scalar accumulator
    
    xorq %rcx, %rcx          # j = 0
    
    # Vectorized: chunks of 4
    movq %r12, %rsi
    shrq $2, %rsi
    testq %rsi, %rsi
    jz q_scalar_only
    
    movq %rsi, %r8
q_vec:
    vmovupd (%r14,%rax,8), %ymm2
    vmovupd (%r9,%rcx,8), %ymm3
    vfmadd231pd %ymm2, %ymm3, %ymm1
    addq $4, %rax
    addq $4, %rcx
    decq %r8
    jnz q_vec
    
    # Reduce
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vshufpd $1, %xmm1, %xmm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, %xmm0, %xmm0
    
q_scalar_only:
    movq %r12, %rsi
    subq %rcx, %rsi          # remaining
    testq %rsi, %rsi
    jz q_row_done
    
q_scalar:
    movsd (%r14,%rax,8), %xmm2
    mulsd (%r9,%rcx,8), %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    incq %rax
    incq %rcx
    decq %rsi
    jnz q_scalar
    
q_row_done:
    vmovsd %xmm0, (%rbx,%r11,8)
    incq %r11
    jmp q_loop
q_done:
    
    # ============ Compute s = A^T * r ============
    xorq %r11, %r11          # j = 0
    
s_loop:
    cmp %r12, %r11
    jge s_done
    
    vxorpd %xmm0, %xmm0, %xmm0       # accumulator
    xorq %rcx, %rcx          # i = 0
    
s_scalar_loop:
    cmp %r13, %rcx
    jge s_col_done
    
    movq %rcx, %rax
    imulq %r12, %rax
    addq %r11, %rax
    movsd (%r14,%rax,8), %xmm2
    mulsd (%r10,%rcx,8), %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    incq %rcx
    jmp s_scalar_loop
    
s_col_done:
    vmovsd %xmm0, (%r15,%r11,8)
    incq %r11
    jmp s_loop
s_done:
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size bicg, .-bicg
