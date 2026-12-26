    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rsp, %rbp
    
    movq %rdi, %r15      # n
    movq %rsi, %r12      # x1
    movq %rdx, %r13      # x2
    movq %rcx, %r14      # y_1
    movq %r8, %rbx       # y_2
    movq %r9, %r11       # A
    
    # Part 1: x1[i] += sum_j A[i*n+j] * y_1[j]
    xorq %rcx, %rcx          # i = 0
    .L1_outer:
    cmpq %rcx, %r15
    jge .L1_done
    movq %rcx, %rdi
    imulq %r15, %rdi         # rdi = i*n
    addq %r11, %rdi          # rdi = &A[i*n]
    xorpd %xmm0, %xmm0
    xorq %rsi, %rsi          # j = 0
    .L1_inner:
    cmpq %rsi, %r15
    jge .L1_inner_end
    vmovsd (%rdi,%rsi,8), %xmm1
    vmovsd (%r14,%rsi,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0
    incq %rsi
    jmp .L1_inner
    .L1_inner_end:
    vmovsd (%r12,%rcx,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r12,%rcx,8)
    incq %rcx
    jmp .L1_outer
    .L1_done:
    
    # Part 2: x2[i] += sum_j A[j*n+i] * y_2[j]
    xorq %rcx, %rcx          # i = 0 (col)
    .L2_outer:
    cmpq %rcx, %r15
    jge .L2_done
    xorpd %xmm0, %xmm0
    xorq %rsi, %rsi          # j = 0
    .L2_inner:
    cmpq %rsi, %r15
    jge .L2_inner_end
    movq %rsi, %rdi
    imulq %r15, %rdi
    addq %rcx, %rdi
    vmovsd (%r11,%rdi,8), %xmm1
    vmovsd (%rbx,%rsi,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0
    incq %rsi
    jmp .L2_inner
    .L2_inner_end:
    vmovsd (%r13,%rcx,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r13,%rcx,8)
    incq %rcx
    jmp .L2_outer
    .L2_done:
    
    vzeroupper
    movq %rbp, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size mvt, .-mvt
