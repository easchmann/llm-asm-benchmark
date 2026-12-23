    .text
    .globl gemm
    .type gemm, @function

gemm:
    # System V calling convention:
    #   rdi = ni
    #   rsi = nj
    #   rdx = nk
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rcx = C
    #   r8  = A
    #   r9  = B

    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp    # align stack to 16

    # Save parameters
    movq %rdi, %r12      # r12 = ni
    movq %rsi, %r13      # r13 = nj
    movq %rdx, %r14      # r14 = nk
    movq %rcx, %r15      # r15 = C
    movq %r8,  %rbx      # rbx = A
    movq %r9,  %rbp      # rbp = B

    # Broadcast alpha and beta to ymm registers
    vbroadcastsd %xmm0, %ymm6   # ymm6 = alpha
    vbroadcastsd %xmm1, %ymm7   # ymm7 = beta

    # Loop over rows of C (i)
    xorl %r8d, %r8d             # i = 0
.Lrow_loop:
    cmpq %r12, %r8
    jge .Ldone

    # Compute pointer to row i of C: C + i*nj
    movq %r8, %rax
    imulq %r13, %rax            # rax = i*nj
    leaq (%r15,%rax,8), %rcx    # rcx = &C[i][0]

    # Scale row i of C by beta
    xorq %r9, %r9               # j = 0
.Lbeta_loop:
    movq %r13, %rax
    subq %r9, %rax
    testq %rax, %rax
    jle .Lbeta_done

    # Process 4 elements at a time if possible
    cmpq $4, %rax
    jl .Lbeta_scalar

    vmovupd (%rcx,%r9,8), %ymm0
    vmulpd %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r9,8)
    addq $4, %r9
    jmp .Lbeta_loop

.Lbeta_scalar:
    movsd (%rcx,%r9,8), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rcx,%r9,8)
    incq %r9
    jmp .Lbeta_loop

.Lbeta_done:

    # Compute pointer to row i of A: A + i*nk
    movq %r8, %rax
    imulq %r14, %rax            # rax = i*nk
    leaq (%rbx,%rax,8), %rsi    # rsi = &A[i][0]

    # Loop over k
    xorq %r10, %r10             # k = 0
.Lk_loop:
    cmpq %r14, %r10
    jge .Lrow_done

    # Load A[i][k] and broadcast
    movsd (%rsi,%r10,8), %xmm0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = A[i][k]

    # Compute pointer to row k of B: B + k*nj
    movq %r10, %rax
    imulq %r13, %rax            # rax = k*nj
    leaq (%rbp,%rax,8), %rdx    # rdx = &B[k][0]

    # Inner loop over j
    xorq %r11, %r11             # j = 0
.Lj_loop:
    movq %r13, %rax
    subq %r11, %rax
    cmpq $0, %rax
    jle .Lk_inc

    # Process 4 elements at a time if possible
    cmpq $4, %rax
    jl .Lj_scalar

    # Load 4 B values
    vmovupd (%rdx,%r11,8), %ymm1
    # Multiply by alpha and A[i][k]
    vmulpd %ymm6, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    # Load 4 C values, add, store
    vmovupd (%rcx,%r11,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%r11,8)
    addq $4, %r11
    jmp .Lj_loop

.Lj_scalar:
    movsd (%rdx,%r11,8), %xmm1
    mulsd %xmm6, %xmm1          # * alpha
    mulsd %xmm0, %xmm1          # * A[i][k]
    movsd (%rcx,%r11,8), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rcx,%r11,8)
    incq %r11
    jmp .Lj_loop

.Lk_inc:
    incq %r10
    jmp .Lk_loop

.Lrow_done:
    incq %r8
    jmp .Lrow_loop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemm, .-gemm
