    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Save callee-saved registers
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Allocate stack space for saved arguments
    subq  $64, %rsp
    
    # Save arguments that we need later
    movq  %rdi, -8(%rbp)     # ni
    movq  %rsi, -16(%rbp)    # nj
    movq  %rdx, -24(%rbp)    # nk
    movq  %rcx, -32(%rbp)    # nl
    vmovsd %xmm0, -40(%rbp)  # alpha
    vmovsd %xmm1, -48(%rbp)  # beta
    
    # Save pointer arguments
    movq  %r8,  -56(%rbp)    # tmp
    movq  %r9,  -64(%rbp)    # A
    movq  16(%rbp), %rax
    movq  %rax, -72(%rbp)    # B
    movq  24(%rbp), %rax
    movq  %rax, -80(%rbp)    # C
    movq  32(%rbp), %rax
    movq  %rax, -88(%rbp)    # D
    
    # Load values into registers for computation
    movq  -8(%rbp), %rdi     # ni
    movq  -16(%rbp), %rsi    # nj
    movq  -24(%rbp), %rdx    # nk
    movq  -32(%rbp), %rcx    # nl
    vmovsd -40(%rbp), %xmm14 # alpha
    vmovsd -48(%rbp), %xmm15 # beta
    movq  -56(%rbp), %rbx    # tmp
    movq  -64(%rbp), %r12    # A
    movq  -72(%rbp), %r13    # B
    movq  -80(%rbp), %r14    # C
    movq  -88(%rbp), %r15    # D

    # ============================================
    # First part: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # ============================================
    xorq  %r8, %r8           # i = 0
.L1_loop_i:
    cmpq  %rdi, %r8
    jge   .L1_end_i
    
    xorq  %r9, %r9           # j = 0
.L1_loop_j:
    cmpq  %rsi, %r9
    jge   .L1_end_j
    
    # compute dot product for tmp[i][j]
    # p = A + i*nk
    movq  %rdx, %rax
    imulq %r8, %rax         # rax = i*nk
    leaq  (%r12,%rax,8), %r10   # r10 = &A[i][0]
    
    # q = B + j
    leaq  (%r13,%r9,8), %r11    # r11 = &B[0][j]
    
    # sum in xmm0
    vxorpd %xmm0, %xmm0, %xmm0
    xorq  %rax, %rax         # k = 0
.L1_loop_k:
    cmpq  %rdx, %rax
    jge   .L1_end_k
    
    # load A[i][k] and B[k][j]
    vmovsd (%r10,%rax,8), %xmm1
    vmovsd (%r11), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    addq  $1, %rax
    addq  %rsi, %r11        # B next row, same column j
    jmp .L1_loop_k
.L1_end_k:
    
    # multiply by alpha
    vmulsd %xmm14, %xmm0, %xmm0
    # store to tmp[i][j]
    movq  %rsi, %rax
    imulq %r8, %rax
    addq  %r9, %rax
    leaq  (%rbx,%rax,8), %r10
    vmovsd %xmm0, (%r10)
    
    incq  %r9
    jmp .L1_loop_j
.L1_end_j:
    incq  %r8
    jmp .L1_loop_i
.L1_end_i:

    # ============================================
    # Second part: D[i][j] = beta*D[i][j] + sum_k tmp[i][k] * C[k][j]
    # ============================================
    xorq  %r8, %r8           # i = 0
.L2_loop_i:
    cmpq  %rdi, %r8
    jge   .L2_end_i
    
    xorq  %r9, %r9           # j = 0
.L2_loop_j:
    cmpq  %rcx, %r9
    jge   .L2_end_j
    
    # compute sum_k tmp[i][k]*C[k][j]
    # tmp[i][k] = *(tmp + i*nj + k)
    # C[k][j] = *(C + k*nl + j)
    movq  %rsi, %rax
    imulq %r8, %rax         # i*nj
    leaq  (%rbx,%rax,8), %r10   # &tmp[i][0]
    
    leaq  (%r14,%r9,8), %r11    # &C[0][j] (but C has nl columns, so step by nl each k)
    
    vxorpd %xmm0, %xmm0, %xmm0
    xorq  %rax, %rax         # k = 0
.L2_loop_k:
    cmpq  %rsi, %rax
    jge   .L2_end_k
    
    vmovsd (%r10,%rax,8), %xmm1
    vmovsd (%r11), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    addq  $1, %rax
    addq  %rcx, %r11        # next row, same column j
    jmp .L2_loop_k
.L2_end_k:
    
    # now D[i][j] = beta*D[i][j] + sum
    # compute D index
    movq  %rcx, %rax
    imulq %r8, %rax
    addq  %r9, %rax
    leaq  (%r15,%rax,8), %r10
    vmovsd (%r10), %xmm1
    vmulsd %xmm15, %xmm1, %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r10)
    
    incq  %r9
    jmp .L2_loop_j
.L2_end_j:
    incq  %r8
    jmp .L2_loop_i
.L2_end_i:

    # Epilogue: restore callee-saved registers
    addq  $64, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
    .size mm2, .-mm2
