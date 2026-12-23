.globl gesummv
.type gesummv, @function
.p2align 4
gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Arguments:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp (unused)
    # r8  = x
    # r9  = y

    movq    %rdi, %r14          # r14 = n
    testq   %r14, %r14
    jle     .Lend               # if n <= 0, return

    xorq    %rbx, %rbx          # i = 0

.Louter:
    # Compute row pointers: A_row = A + i*n*8, B_row = B + i*n*8
    movq    %rbx, %rax
    imulq   %r14, %rax          # rax = i * n
    leaq    (%rsi, %rax, 8), %r12   # r12 = A_row
    leaq    (%rdx, %rax, 8), %r13   # r13 = B_row

    # Scalar accumulators for dot products
    vxorpd  %xmm7, %xmm7, %xmm7   # sumA = 0
    vxorpd  %xmm8, %xmm8, %xmm8   # sumB = 0

    xorq    %r10, %r10          # j = 0

.Linner:
    cmpq    %r14, %r10
    jge     .Linner_end

    # Check if we have at least 4 elements remaining
    leaq    4(%r10), %r11
    cmpq    %r14, %r11
    jg      .Lremainder

    # Vectorized 4-element chunk
    vmovupd (%r12, %r10, 8), %ymm2   # load A[i, j:j+4]
    vmovupd (%r13, %r10, 8), %ymm3   # load B[i, j:j+4]
    vmovupd (%r8,  %r10, 8), %ymm4   # load x[j:j+4]

    vmulpd  %ymm2, %ymm4, %ymm5      # A_chunk * x_chunk
    vmulpd  %ymm3, %ymm4, %ymm6      # B_chunk * x_chunk

    # Horizontal sum of the 4 products
    vhaddpd %ymm5, %ymm5, %ymm5
    vhaddpd %ymm5, %ymm5, %ymm5
    vhaddpd %ymm6, %ymm6, %ymm6
    vhaddpd %ymm6, %ymm6, %ymm6

    # Accumulate into scalar sums
    vaddsd  %xmm5, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm8, %xmm8

    addq    $4, %r10
    jmp     .Linner

.Lremainder:
    # Handle remaining 1-3 elements
    cmpq    %r14, %r10
    jge     .Linner_end

    movsd   (%r12, %r10, 8), %xmm2
    movsd   (%r13, %r10, 8), %xmm3
    movsd   (%r8,  %r10, 8), %xmm4

    mulsd   %xmm4, %xmm2
    mulsd   %xmm4, %xmm3

    addsd   %xmm2, %xmm7
    addsd   %xmm3, %xmm8

    addq    $1, %r10
    jmp     .Lremainder

.Linner_end:
    # y[i] = alpha * sumA + beta * sumB
    mulsd   %xmm0, %xmm7          # alpha * sumA
    mulsd   %xmm1, %xmm8          # beta * sumB
    addsd   %xmm8, %xmm7
    movsd   %xmm7, (%r9, %rbx, 8) # store y[i]

    incq    %rbx
    cmpq    %r14, %rbx
    jl      .Louter

.Lend:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
.size gesummv, .-gesummv
