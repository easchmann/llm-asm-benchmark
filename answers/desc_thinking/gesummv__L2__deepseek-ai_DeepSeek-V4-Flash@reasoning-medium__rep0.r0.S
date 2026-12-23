    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments
    movq %rdi, %r12          # n
    vmovsd %xmm0, %xmm14     # alpha
    vmovsd %xmm1, %xmm13     # beta
    movq %rdx, %r15          # A
    movq %rcx, %r14          # B
    movq %r9, %r13           # x
    movq 48(%rsp), %rbx      # y (8th argument, on stack)

    # Row pointers for current row
    movq %r15, %r10          # rowA = A
    movq %r14, %r11          # rowB = B

    xorl %r8d, %r8d          # i = 0

.Louter_loop:
    cmpq %r8, %r12           # if i >= n, exit
    jge .Louter_end

    # Initialize vector accumulators and j
    xorl %r9d, %r9d          # j = 0
    vxorpd %ymm0, %ymm0, %ymm0   # sumA_vec = 0
    vxorpd %ymm1, %ymm1, %ymm1   # sumB_vec = 0

    # Check if at least 4 elements remain
    movq %r12, %rax
    subq %r9, %rax           # n - j
    cmpq $4, %rax
    jl .Lafter_vector

.Lvector_loop:
    # Load 4 elements from x, A, B
    vmovupd (%r13,%r9,8), %ymm2   # x[j..j+3]
    vmovupd (%r10,%r9,8), %ymm3   # A[i][j..j+3]
    vmovupd (%r11,%r9,8), %ymm4   # B[i][j..j+3]

    # sumA_vec += x * A
    vmulpd %ymm2, %ymm3, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0

    # sumB_vec += x * B
    vmulpd %ymm2, %ymm4, %ymm6
    vaddpd %ymm6, %ymm1, %ymm1

    addq $4, %r9
    movq %r12, %rax
    subq %r9, %rax
    cmpq $4, %rax
    jge .Lvector_loop

.Lafter_vector:
    # Reduce ymm0 -> scalar sumA_vec
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm0, %xmm2, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0[0] = sumA_vec

    # Reduce ymm1 -> scalar sumB_vec
    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm1, %xmm3, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1   # xmm1[0] = sumB_vec

    # Scalar tail sums
    vxorpd %xmm5, %xmm5, %xmm5
    vxorpd %xmm6, %xmm6, %xmm6

    cmpq %r9, %r12
    jle .Ltail_done           # if j >= n, skip tail

.Ltail_loop:
    # Load scalar elements
    vmovsd (%r13,%r9,8), %xmm7  # x[j]
    vmovsd (%r10,%r9,8), %xmm8  # A[i][j]
    vmovsd (%r11,%r9,8), %xmm9  # B[i][j]

    # sumA_tail += x * A
    vmulsd %xmm7, %xmm8, %xmm8
    vaddsd %xmm8, %xmm5, %xmm5

    # sumB_tail += x * B
    vmulsd %xmm7, %xmm9, %xmm9
    vaddsd %xmm9, %xmm6, %xmm6

    incq %r9
    cmpq %r12, %r9
    jl .Ltail_loop

.Ltail_done:
    # Add tail sums to vector sums
    vaddsd %xmm5, %xmm0, %xmm0   # sumA
    vaddsd %xmm6, %xmm1, %xmm1   # sumB

    # y[i] = alpha * sumA + beta * sumB
    vmulsd %xmm14, %xmm0, %xmm0  # alpha * sumA
    vmulsd %xmm13, %xmm1, %xmm1  # beta * sumB
    vaddsd %xmm1, %xmm0, %xmm0

    # Store y[i]
    vmovsd %xmm0, (%rbx,%r8,8)

    # Advance row pointers by n*8 bytes
    leaq (%r10,%r12,8), %r10
    leaq (%r11,%r12,8), %r11

    incq %r8
    jmp .Louter_loop

.Louter_end:
    vzeroupper
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
