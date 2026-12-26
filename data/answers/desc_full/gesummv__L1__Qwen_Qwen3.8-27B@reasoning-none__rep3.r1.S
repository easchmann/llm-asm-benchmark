    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = A
    # r8 = B
    # r9 = tmp
    # r10 = x
    # r11 = y

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    subq    $32, %rsp
    movsd   %xmm0, -8(%rsp)      # alpha
    movsd   %xmm1, -16(%rsp)     # beta

    movq    %rdi, %r12        # r12 = n
    movq    %rdx, %r13        # r13 = A
    movq    %r8, %r14         # r14 = B
    movq    %r10, %r15        # r15 = x
    # r9 = tmp, r11 = y

    # Outer loop: i = 0 to n-1
    xorl    %esi, %esi        # esi = i = 0

.Lrow_loop:
    # Compute i*n
    movq    %rsi, %rdx
    imulq   %r12, %rdx        # rdx = i * n

    # Pointers:
    # A_row = A + i*n
    # B_row = B + i*n
    # x_ptr = x

    leaq    (%r13, %rdx, 8), %rax   # rax = A + i*n*8
    leaq    (%r14, %rdx, 8), %rbx   # rbx = B + i*n*8

    # Initialize sums
    xorpd   %xmm0, %xmm0      # sumA = 0
    xorpd   %xmm1, %xmm1      # sumB = 0

    # j loop: j = 0 to n-1
    movq    %r12, %rcx        # rcx = j counter = n
    movq    %r15, %r8         # r8 = x pointer

.Linner_loop:
    # Load x[j]
    movsd   (%r8), %xmm2
    addq    $8, %r8

    # Load A[i*n+j]
    movsd   (%rax), %xmm3
    addq    $8, %rax

    # Load B[i*n+j]
    movsd   (%rbx), %xmm4
    addq    $8, %rbx

    # Multiply and accumulate
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm0      # sumA += A[i][j] * x[j]

    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm1      # sumB += B[i][j] * x[j]

    # Decrement and loop
    subq    $1, %rcx
    jne     .Linner_loop

    # Now compute y[i] = alpha * sumA + beta * sumB
    # sumA is in xmm0, sumB is in xmm1
    # alpha is at -8(%rsp), beta is at -16(%rsp)

    # tmp[i] = sumA
    movsd   %xmm0, -8(%r9, %rsi, 8)   # tmp[i] = sumA

    # Compute alpha * sumA + beta * sumB
    # First: alpha * sumA
    movsd   -8(%rsp), %xmm2      # xmm2 = alpha
    mulsd   %xmm0, %xmm2         # xmm2 = alpha * sumA

    # Then: beta * sumB
    movsd   -16(%rsp), %xmm3     # xmm3 = beta
    mulsd   %xmm1, %xmm3         # xmm3 = beta * sumB

    # Add them
    addsd   %xmm3, %xmm2         # xmm2 = alpha * sumA + beta * sumB

    # Store to y[i]
    movsd   %xmm2, -8(%r11, %rsi, 8)   # y[i] = xmm2

    # Increment i
    addq    $1, %rsi
    cmpq    %r12, %rsi
    jl      .Lrow_loop

    # Epilogue
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gesummv, .-gesummv
