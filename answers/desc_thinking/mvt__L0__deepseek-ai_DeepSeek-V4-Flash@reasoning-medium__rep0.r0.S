    .text
    .globl mvt
    .type mvt, @function
mvt:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12         # r12 = n
    testq %r12, %r12
    jle .L_done             # n <= 0 (shouldn't happen, but safe)

    # Save x2 pointer for later
    movq %rdx, %rbp

    # Setup for x1 update
    movq %rsi, %r14         # r14 = x1 (moving pointer)
    movq %rcx, %rbx         # rbx = y_1 base
    movq %r9, %r15          # r15 = A (row pointer)
    xorl %r13d, %r13d       # i = 0

.L_x1_outer:
    cmpq %r12, %r13
    jge .L_x1_done

    # Inner loop for row i
    movq %rbx, %rcx         # rcx = y_1 start
    xorl %edx, %edx         # j = 0
    vpxor %ymm0, %ymm0, %ymm0   # sum = 0.0

    # Vectorized 4-way loop
.L_x1_vec:
    movq %r12, %rax
    subq %rdx, %rax         # n - j
    cmpq $4, %rax
    jl .L_x1_vec_done
    vmovupd (%r15,%rdx,8), %ymm1   # A[i*n+j .. j+3]
    vmovupd (%rcx,%rdx,8), %ymm2   # y_1[j .. j+3]
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rdx
    jmp .L_x1_vec

.L_x1_vec_done:
    # Reduce ymm0 to scalar in xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vextractf128 $0, %ymm0, %xmm0
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0[0] = sum of all four

    # Scalar tail for remaining elements
.L_x1_scalar:
    cmpq %r12, %rdx
    jge .L_x1_scalar_done
    vmovsd (%r15,%rdx,8), %xmm1
    vmovsd (%rcx,%rdx,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rdx
    jmp .L_x1_scalar

.L_x1_scalar_done:
    # Add dot product to x1[i]
    vaddsd (%r14), %xmm0, %xmm0
    vmovsd %xmm0, (%r14)

    # Advance pointers/counters
    addq $8, %r14           # x1[i+1]
    movq %r12, %rax
    shlq $3, %rax           # n*8
    addq %rax, %r15         # next row of A
    incq %r13
    jmp .L_x1_outer

.L_x1_done:

    # Now x2 update
    movq %r9, %r15          # r15 = A (row pointer)
    movq %rbp, %rbx         # rbx = x2 base
    xorl %r13d, %r13d       # j = 0

.L_x2_outer:
    cmpq %r12, %r13
    jge .L_x2_done

    # Load y_2[j] and broadcast
    vmovsd (%r8,%r13,8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Inner loop over i
    xorl %ecx, %ecx         # i = 0

.L_x2_vec:
    movq %r12, %rax
    subq %rcx, %rax         # n - i
    cmpq $4, %rax
    jl .L_x2_vec_done
    vmovupd (%r15,%rcx,8), %ymm0   # A[j*n+i .. i+3]
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd (%rbx,%rcx,8), %ymm1   # x2[i .. i+3]
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rbx,%rcx,8)
    addq $4, %rcx
    jmp .L_x2_vec

.L_x2_vec_done:
    # Scalar tail
.L_x2_scalar:
    cmpq %r12, %rcx
    jge .L_x2_inner_done
    vmovsd (%r15,%rcx,8), %xmm0
    vmulsd %xmm3, %xmm0, %xmm0
    vaddsd (%rbx,%rcx,8), %xmm0, %xmm0
    vmovsd %xmm0, (%rbx,%rcx,8)
    incq %rcx
    jmp .L_x2_scalar

.L_x2_inner_done:
    # Advance row pointer by n*8
    movq %r12, %rax
    shlq $3, %rax
    addq %rax, %r15
    incq %r13
    jmp .L_x2_outer

.L_x2_done:

    # Cleanup and return
.L_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size mvt, .-mvt
