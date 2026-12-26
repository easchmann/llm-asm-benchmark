    .text
    .globl trmv
    .type trmv, @function

trmv:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # System V: rdi=n, rsi=L, rdx=x, rcx=y
    movq    %rdi, %r14
    testq   %r14, %r14
    jle     .Ldone

    xorq    %r12, %r12              # r12 = i = 0

.Louter:
    # Compute &L[i*n]
    movq    %r12, %r13
    imulq   %r14, %r13
    leaq    (%rsi, %r13, 8), %r13   # r13 = &L[i*n]

    # Inner loop: j = 0 to i (inclusive)
    movq    %r12, %r15              # r15 = i+1 iterations remaining
    leaq    1(%r12), %r15           # r15 = i + 1
    movq    %r13, %r8               # r8 = L row pointer
    movq    %rdx, %r9               # r9 = x pointer
    xorpd   %xmm0, %xmm0            # accumulator = 0.0

.Linner:
    vmovsd  (%r8), %xmm1
    vmulsd  (%r9), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r8
    addq    $8, %r9
    decq    %r15
    jae     .Linner

    # Store y[i] = accumulator
    vmovsd  %xmm0, (%rcx, %r12, 8)

    incq    %r12
    cmpq    %r14, %r12
    jl      .Louter

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size trmv, .-trmv
