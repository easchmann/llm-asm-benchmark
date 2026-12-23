    .text
    .globl gemm
    .type gemm, @function

gemm:
    # System V calling convention for x86-64:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = C
    # r8 = A
    # r9 = B

    # Save callee-saved registers
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %r10
    push %r11
    push %rbx

    mov %rdi, %r12    # r12 = ni
    mov %rsi, %r13    # r13 = nj
    mov %rdx, %r14    # r14 = nk
    mov %rcx, %r15    # r15 = C
    mov %r8, %r10     # r10 = A
    mov %r9, %r11     # r11 = B

    # Save alpha and beta to stack
    subq $32, %rsp
    movsd %xmm0, 0(%rsp)   # alpha
    movsd %xmm1, 8(%rsp)   # beta

    # i = 0
    xorq %rbx, %rbx

    i_loop:
    cmpq %r12, %rbx
    jge i_loop_end

    # Multiply C[i*nj..i*nj+nj-1] by beta
    movq %rbx, %rax
    imulq %r13, %rax   # rax = i * nj
    leaq (%r15, %rax, 8), %rax  # rax = &C[i*nj]

    xorq %rdx, %rdx  # j = 0
    beta_loop:
    cmpq %r13, %rdx
    jge beta_loop_end
    movsd 8(%rsp), %xmm0
    mulsd (%rax, %rdx, 8), %xmm0
    movsd %xmm0, (%rax, %rdx, 8)
    incq %rdx
    jmp beta_loop
    beta_loop_end:

    # k loop
    xorq %rdx, %rdx  # k = 0
    k_loop:
    cmpq %r14, %rdx
    jge k_loop_end

    # a_val = A[i*nk + k]
    movq %rbx, %rax
    imulq %r14, %rax   # rax = i * nk
    addq %rdx, %rax     # rax = i*nk + k
    movsd (%r10, %rax, 8), %xmm2

    # b_row = &B[k*nj]
    movq %rdx, %rax
    imulq %r13, %rax   # rax = k * nj
    leaq (%r11, %rax, 8), %rax  # rax = &B[k*nj]

    # c_row = &C[i*nj]
    movq %rbx, %rcx
    imulq %r13, %rcx   # rcx = i * nj
    leaq (%r15, %rcx, 8), %rcx  # rcx = &C[i*nj]

    # j loop: C[i*nj+j] += alpha * a_val * B[k*nj+j]
    xorq %rdi, %rdi  # j = 0
    j_loop:
    cmpq %r13, %rdi
    jge j_loop_end
    movsd (%rax, %rdi, 8), %xmm3   # B[k*nj+j]
    movsd 0(%rsp), %xmm0           # alpha
    mulsd %xmm2, %xmm0             # alpha * a_val
    mulsd %xmm3, %xmm0             # alpha * a_val * B[k*nj+j]
    movsd (%rcx, %rdi, 8), %xmm4   # C[i*nj+j]
    addsd %xmm0, %xmm4             # C[i*nj+j] += ...
    movsd %xmm4, (%rcx, %rdi, 8)   # store back
    incq %rdi
    jmp j_loop
    j_loop_end:

    incq %rdx  # k++
    jmp k_loop
    k_loop_end:

    incq %rbx  # i++
    jmp i_loop
    i_loop_end:

    # Restore stack and registers
    addq $32, %rsp
    pop %rbx
    pop %r11
    pop %r10
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret

    .size gemm, .-gemm
