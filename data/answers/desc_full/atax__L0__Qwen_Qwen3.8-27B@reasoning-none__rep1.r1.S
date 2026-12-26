    .text
    .globl atax
    .type atax, @function

atax:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = x
    # r8  = y
    # r9  = tmp

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Set up pointers
    movq    %rdi, %r12      # r12 = m
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = x
    movq    %r8,  %rbx      # rbx = y
    movq    %r9,  %r10      # r10 = tmp

    # Zero out y[0..n-1]
    testq   %r13, %r13
    je      .Ldone

    movq    %r13, %rcx      # rcx = n
    xorps   %xmm0, %xmm0
    .Lzero_y:
    testq   %rcx, %rcx
    jle     .Lzero_y_done
    subq    $1, %rcx
    movsd   %xmm0, (%rbx, %rcx, 8)
    jmp     .Lzero_y
    .Lzero_y_done:

    # Outer loop over i
    xorq    %r11, %r11      # r11 = i
    .Louter:
    cmpq    %r12, %r11
    jge     .Ldone

    # Compute tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    movq    %r11, %rax
    imulq   %r13, %rax       # rax = i*n
    leaq    (%r14, %rax, 8), %r9  # r9 = &A[i*n]

    # Compute dot product
    movq    %r13, %rcx       # rcx = n
    xorps   %xmm0, %xmm0     # accumulator = 0
    .Linner1:
    testq   %rcx, %rcx
    jle     .Linner1_done
    subq    $1, %rcx
    movsd   (%r9, %rcx, 8), %xmm1    # xmm1 = A[i*n + j]
    movsd   (%r15, %rcx, 8), %xmm2   # xmm2 = x[j]
    mulsd   %xmm2, %xmm1             # xmm1 = A[i*n+j] * x[j]
    addsd   %xmm1, %xmm0             # xmm0 += xmm1
    jmp     .Linner1
    .Linner1_done:
    # xmm0 = tmp[i]
    movq    %r11, %rax
    movsd   %xmm0, (%r10, %rax, 8)   # tmp[i] = xmm0

    # Second inner loop: for j = 0..n-1: y[j] += A[i*n+j] * tmp[i]
    # xmm0 still holds tmp[i]
    movq    %r13, %rcx       # rcx = n
    .Linner2:
    testq   %rcx, %rcx
    jle     .Linner2_done
    subq    $1, %rcx
    movsd   (%r9, %rcx, 8), %xmm1    # xmm1 = A[i*n + j]
    mulsd   %xmm0, %xmm1             # xmm1 = A[i*n+j] * tmp[i]
    movsd   (%rbx, %rcx, 8), %xmm2   # xmm2 = y[j]
    addsd   %xmm1, %xmm2             # xmm2 += xmm1
    movsd   %xmm2, (%rbx, %rcx, 8)   # y[j] = xmm2
    jmp     .Linner2
    .Linner2_done:

    # Increment i
    addq    $1, %r11
    jmp     .Louter

.Ldone:
    # Restore callee-saved registers
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size atax, .-atax
