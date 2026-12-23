    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Arguments (System V ABI, x86-64 Linux):
    #   %rdi = n
    #   %xmm0 = alpha
    #   %xmm1 = beta
    #   %rsi = A
    #   %rdx = B
    #   %rcx = tmp
    #   %r8  = x
    #   %r9  = y

    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $8, %rsp        # Align stack to 16 bytes (8 pushes + return = 72, need 80)

    # Move arguments to callee-saved registers
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = A
    movq    %rdx, %r14      # r14 = B
    movq    %rcx, %r15      # r15 = tmp
    movq    %r8,  %r10      # r10 = x
    movq    %r9,  %r11      # r11 = y

    # Save alpha and beta to callee-saved xmm registers
    movsd   %xmm0, %xmm10   # xmm10 = alpha
    movsd   %xmm1, %xmm11   # xmm11 = beta

    # Outer loop: for i = 0 to n-1
    xorq    %rax, %rax      # i = 0

    .LC0:
    cmpq    %r12, %rax      # i < n?
    jge     .LC1             # if i >= n, done

    # Initialize tmp[i] = 0.0 and y[i] = 0.0
    xorpd   %xmm2, %xmm2    # xmm2 = 0.0

    # tmp[i] = 0.0
    leaq    (%r15, %rax, 8), %rcx
    movsd   %xmm2, (%rcx)

    # y[i] = 0.0
    leaq    (%r11, %rax, 8), %rcx
    movsd   %xmm2, (%rcx)

    # Inner loop: for j = 0 to n-1
    xorq    %rbx, %rbx      # j = 0

    # Precompute row offsets
    movq    %rax, %rcx
    movq    %r12, %rdx
    imulq   %rdx, %rcx      # rcx = i * n

    # A_row = A + i*n
    leaq    (%r13, %rcx, 8), %r8
    # B_row = B + i*n
    leaq    (%r14, %rcx, 8), %r9

    .LC2:
    cmpq    %r12, %rbx      # j < n?
    jge     .LC3             # if j >= n, done with inner loop

    # Load A[i*n + j]
    leaq    (%r8, %rbx, 8), %rcx
    movsd   (%rcx), %xmm3   # xmm3 = A[i*n + j]

    # Load x[j]
    leaq    (%r10, %rbx, 8), %rcx
    movsd   (%rcx), %xmm4   # xmm4 = x[j]

    # tmp[i] += A[i*n + j] * x[j]
    leaq    (%r15, %rax, 8), %rcx
    mulsd   %xmm4, %xmm3    # xmm3 = A[i*n+j] * x[j]
    addsd   (%rcx), %xmm3   # xmm3 = tmp[i] + A*x
    movsd   %xmm3, (%rcx)   # tmp[i] = xmm3

    # Load B[i*n + j]
    leaq    (%r9, %rbx, 8), %rcx
    movsd   (%rcx), %xmm5   # xmm5 = B[i*n + j]

    # y[i] += B[i*n + j] * x[j]
    leaq    (%r11, %rax, 8), %rcx
    mulsd   %xmm4, %xmm5    # xmm5 = B[i*n+j] * x[j]
    addsd   (%rcx), %xmm5   # xmm5 = y[i] + B*x
    movsd   %xmm5, (%rcx)   # y[i] = xmm5

    incq    %rbx
    jmp     .LC2

.LC3:
    # y[i] = alpha * tmp[i] + beta * y[i]
    # Load tmp[i] and y[i]
    leaq    (%r15, %rax, 8), %rcx
    leaq    (%r11, %rax, 8), %rdx

    movsd   (%rcx), %xmm6   # xmm6 = tmp[i]
    movsd   (%rdx), %xmm7   # xmm7 = y[i]

    # xmm6 = alpha * tmp[i]
    mulsd   %xmm10, %xmm6

    # xmm7 = beta * y[i]
    mulsd   %xmm11, %xmm7

    # y[i] = xmm6 + xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, (%rdx)

    incq    %rax
    jmp     .LC0

.LC1:
    # Epilogue
    addq    $8, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
