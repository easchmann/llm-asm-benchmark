.text
.globl bicg
.type bicg, @function
bicg:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12        # m
    movq %rsi, %r13        # n
    movq %rdx, %r14        # A
    movq %rcx, %rbx        # s
    movq %r8, %r15         # q
    movq %r9, %rbp         # p
    movq 56(%rsp), %rsi    # r

    # Zero out s
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %ecx, %ecx
    movq %r12, %r8
.zero_loop:
    cmpq %r8, %rcx
    jge .zero_done
    leaq 4(%rcx), %rax
    cmpq %rax, %r8
    jl .zero_scalar
    vmovupd %ymm0, (%rbx,%rcx,8)
    addq $4, %rcx
    jmp .zero_loop
.zero_scalar:
    movq $0, (%rbx,%rcx,8)
    incq %rcx
    jmp .zero_loop
.zero_done:

    # Compute s = A^T * r
    xorl %edi, %edi        # i = 0
    movq %r14, %rdx        # row_ptr = A
.s_row_loop:
    cmpq %r13, %rdi
    jge .s_done

    vmovsd (%rsi,%rdi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    xorl %ecx, %ecx
    movq %r12, %r8
.s_col_loop:
    cmpq %r8, %rcx
    jge .s_next_row
    leaq 4(%rcx), %rax
    cmpq %rax, %r8
    jl .s_col_scalar

    vmovupd (%rdx,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%rbx,%rcx,8), %ymm3
    vaddpd %ymm3, %ymm2, %ymm3
    vmovupd %ymm3, (%rbx,%rcx,8)
    addq $4, %rcx
    jmp .s_col_loop
.s_col_scalar:
    vmovsd (%rdx,%rcx,8), %xmm2
    vmovsd (%rbx,%rcx,8), %xmm3
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rbx,%rcx,8)
    incq %rcx
    jmp .s_col_loop
.s_next_row:
    leaq (%rdx,%r12,8), %rdx
    incq %rdi
    jmp .s_row_loop
.s_done:

    # Compute q = A * p
    xorl %edi, %edi        # i = 0
    movq %r14, %rdx        # row_ptr = A
.q_row_loop:
    cmpq %r13, %rdi
    jge .q_done

    vxorpd %ymm0, %ymm0, %ymm0      # 4-wide accumulator
    vxorpd %xmm3, %xmm3, %xmm3      # scalar remainder accumulator

    xorl %ecx, %ecx
    movq %r12, %r8                  # m

    # Vectorized 4-at-a-time loop
.q_vec_loop:
    cmpq %r8, %rcx
    jge .q_sum
    leaq 4(%rcx), %rax
    cmpq %rax, %r8
    jl .q_scalar_loop

    vmovupd (%rdx,%rcx,8), %ymm1
    vmovupd (%rbp,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rcx
    jmp .q_vec_loop

    # Scalar remainder loop
.q_scalar_loop:
    cmpq %r8, %rcx
    jge .q_sum
    vmovsd (%rdx,%rcx,8), %xmm1
    vmovsd (%rbp,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    incq %rcx
    jmp .q_scalar_loop

.q_sum:
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Add scalar remainder
    vaddsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (%r15,%rdi,8)

    leaq (%rdx,%r12,8), %rdx
    incq %rdi
    jmp .q_row_loop
.q_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size bicg, .-bicg
