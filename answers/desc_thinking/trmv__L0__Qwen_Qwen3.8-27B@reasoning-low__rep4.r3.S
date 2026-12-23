    .text
    .globl trmv
    .type  trmv, @function

trmv:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // rdi = n, rsi = L, rdx = x, rcx = y
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdx, %r14          // r14 = x base
    xorq    %r12, %r12          // r12 = i = 0

.Louter:
    // r12 = i
    // Compute &L[i * n] (byte address)
    movq    %r12, %r13
    imulq   %rdi, %r13              // r13 = i * n (element index)
    leaq    (%rsi, %r13, 8), %r13  // r13 = L + (i*n)*8 bytes

    // Set up inner loop: sum L[i*n+j] * x[j] for j = 0..i
    xorpd   %xmm0, %xmm0           // accumulator = 0.0
    leaq    1(%r12), %r15          // r15 = i + 1 (number of terms)
    movq    %r13, %r8              // r8 = &L[i*n + 0]
    movq    %r14, %r9              // r9 = &x[0]

.Linner:
    movsd   (%r8), %xmm1
    movsd   (%r9), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r8
    addq    $8, %r9
    decq    %r15
    jnz     .Linner

    movsd   %xmm0, (%rcx)          // y[i] = sum
    addq    $8, %rcx
    incq    %r12
    cmpq    %rdi, %r12
    jl      .Louter

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size  trmv, .-trmv
