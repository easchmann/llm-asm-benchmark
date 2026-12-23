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
    #   8(%rbp) = r (input, length n)  -- but need to account for pushes
    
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
    movq 16(%rbp), %r10      # r (after 5 pushes of 8 bytes each + rbp = 48 bytes, so r is at 16(%rbp))
    
    # q = A * p
    # For each row i in [0, n), compute sum_j A[i*m+j] * p[j]
    xorq %r11, %r11          # i = 0
q_loop:
    cmp %r13, %r11
    jge q_done
    
    # Compute dot product for row i
    vxorpd %xmm0, %xmm0, %xmm0       # scalar accumulator
    xorq %rcx, %rcx          # j = 0
    
    # Vectorized loop using ymm registers (4 doubles at a time)
    movq %r12, %rax
    imulq %r11, %rax         # rax = i*m (row offset)
    movq %r12, %rsi
    subq %rcx, %rsi          # remaining elements
    
    # Process in chunks of 4
    movq %rsi, %rdi          # save original remaining
    shrq $2, %rsi            # number of 4-element chunks
    testq %rsi, %rsi
    jz q_no_vector
    
    vxorpd %ymm1, %ymm1, %ymm1       # vector accumulator
    movq %rsi, %r8
q_vec_loop:
    vmovupd (%r14,%rax,8), %ymm2     # A[i*m+j..j+3]
    vmovupd (%r9,%rcx,8), %ymm3      # p[j..j+3]
    vfmadd231pd %ymm2, %ymm3, %ymm1
    addq $4, %rax
    addq $4, %rcx
    decq %r8
    jnz q_vec_loop
    
    # Reduce ymm1 to scalar
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vshufpd $1, %xmm1, %xmm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, %xmm0
    
q_no_vector:
    # Process remaining elements (0-3)
    movq %r12, %rsi
    subq %rcx, %rsi
    testq %rsi, %rsi
    jz q_row_done
    
q_scalar_loop:
    movsd (%r14,%rax,8), %xmm2
    mulsd (%r9,%rcx,8), %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    incq %rax
    incq %rcx
    decq %rsi
    jnz q_scalar_loop
    
q_row_done:
    vmovsd %xmm0, (%rbx,%r11,8)      # q[i] = result
    incq %r11
    jmp q_loop
q_done:
    
    # s = A^T * r
    # For each column j in [0, m), compute sum_i A[i*m+j] * r[i]
    xorq %r11, %r11          # j = 0
s_loop:
    cmp %r12, %r11
    jge s_done
    
    vxorpd %xmm0, %xmm0, %xmm0       # scalar accumulator
    xorq %rcx, %rcx          # i = 0
    
    # Vectorized loop
    movq %r13, %rsi
    subq %rcx, %rsi          # remaining elements
    
    # Process in chunks of 4
    shrq $2, %rsi
    testq %rsi, %rsi
    jz s_no_vector
    
    vxorpd %ymm1, %ymm1, %ymm1       # vector accumulator
    movq %rsi, %r8
s_vec_loop:
    # Compute index = i*m + j
    movq %rcx, %rax
    imulq %r12, %rax
    addq %r11, %rax          # A[i*m+j]
    vmovupd (%r14,%rax,8), %ymm2     # A[i*m+j..i*m+j+3]
    vmovupd (%r10,%rcx,8), %ymm3     # r[i..i+3]
    vfmadd231pd %ymm2, %ymm3, %ymm1
    addq $4, %rcx
    decq %r8
    jnz s_vec_loop
    
    # Reduce ymm1 to scalar
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vshufpd $1, %xmm1, %xmm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, %xmm0
    
s_no_vector:
    # Process remaining elements (0-3)
    movq %r13, %rsi
    subq %rcx, %rsi
    testq %rsi, %rsi
    jz s_col_done
    
s_scalar_loop:
    movq %rcx, %rax
    imulq %r12, %rax
    addq %r11, %rax
    movsd (%r14,%rax,8), %xmm2
    mulsd (%r10,%rcx,8), %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    incq %rcx
    decq %rsi
    jnz s_scalar_loop
    
s_col_done:
    vmovsd %xmm0, (%r15,%r11,8)      # s[j] = result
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
