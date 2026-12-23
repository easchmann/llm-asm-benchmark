    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp            # align stack to 16 bytes

    # Register mapping:
    #   rdi = n
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rsi = A
    #   rdx = B
    #   rcx = tmp
    #   r8  = x
    #   r9  = y

    movq %rdi, %r12          # n
    movq %rsi, %r13          # A
    movq %rdx, %r14          # B
    movq %rcx, %r15          # tmp

    # Broadcast alpha and beta into ymm registers
    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha (all lanes)
    vbroadcastsd %xmm1, %ymm1   # ymm1 = beta (all lanes)

    xorq %r10, %r10          # i = 0

.Lrow_loop:
    cmpq %r12, %r10
    jge .Ldone

    # Compute row pointers for A and B
    movq %r10, %rax
    imulq %r12, %rax          # i*n
    leaq (%r13,%rax,8), %rcx  # A + i*n*8  (row i pointer)
    leaq (%r14,%rax,8), %rdx  # B + i*n*8

    # Initialize accumulators for tmp and y
    vxorpd %ymm2, %ymm2, %ymm2   # sum_tmp = 0
    vxorpd %ymm3, %ymm3, %ymm3   # sum_y   = 0

    xorq %r11, %r11              # j = 0

.Linner_loop:
    cmpq %r12, %r11
    jge .Lend_inner

    # Load x[j]
    movsd (%r8,%r11,8), %xmm4    # x[j]
    vbroadcastsd %xmm4, %ymm4    # ymm4 = x[j] in all lanes

    # Load A[i][j] and multiply-accumulate
    movsd (%rcx,%r11,8), %xmm5   # A[i][j]
    vbroadcastsd %xmm5, %ymm5    # ymm5 = A[i][j] in all lanes
    vmulpd %ymm4, %ymm5, %ymm6   # ymm6 = x[j] * A[i][j]
    vaddpd %ymm2, %ymm6, %ymm2   # sum_tmp += ...

    # Load B[i][j] and multiply-accumulate
    movsd (%rdx,%r11,8), %xmm7   # B[i][j]
    vbroadcastsd %xmm7, %ymm7    # ymm7 = B[i][j] in all lanes
    vmulpd %ymm4, %ymm7, %ymm8   # ymm8 = x[j] * B[i][j]
    vaddpd %ymm3, %ymm8, %ymm3   # sum_y += ...

    incq %r11
    jmp .Linner_loop

.Lend_inner:
    # Reduce ymm2 to scalar (sum_tmp)
    vextractf128 $1, %ymm2, %xmm6
    vaddpd %xmm6, %xmm2, %xmm2
    vmovddup %xmm2, %xmm6
    vaddpd %xmm6, %xmm2, %xmm2   # lower double holds sum_tmp

    # Reduce ymm3 to scalar (sum_y)
    vextractf128 $1, %ymm3, %xmm7
    vaddpd %xmm7, %xmm3, %xmm3
    vmovddup %xmm3, %xmm7
    vaddpd %xmm7, %xmm3, %xmm3   # lower double holds sum_y

    # tmp[i] = sum_tmp
    movsd %xmm2, (%r15,%r10,8)

    # y[i] = alpha * tmp[i] + beta * sum_y
    vmovsd (%r15,%r10,8), %xmm4  # tmp[i]
    vmulsd %xmm4, %xmm0, %xmm5   # alpha * tmp[i]
    vmulsd %xmm3, %xmm1, %xmm6   # beta * sum_y
    vaddsd %xmm5, %xmm6, %xmm7   # result
    movsd %xmm7, (%r9,%r10,8)

    incq %r10
    jmp .Lrow_loop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret
    .size gesummv, .-gesummv
