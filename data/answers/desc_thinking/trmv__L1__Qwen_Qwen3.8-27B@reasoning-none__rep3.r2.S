    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Arguments: %rdi = n, %rsi = L, %rdx = x, %rcx = y
    #
    # We compute:
    #   for each row i (0 to n-1):
    #       y[i] = sum over j=0 to i of L[i][j] * x[j]
    #
    # L is row-major: L[i][j] is at L + i*n + j
    # Only lower triangle (j <= i) is used.

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = L base
    movq    %rdx, %r13      # r13 = x base
    movq    %rcx, %r14      # r14 = y base

    testq   %rbx, %rbx
    jle     .Lret

    # i = 0 to n-1
    xorl    %esi, %esi      # esi = i

.Louter_loop:
    # esi = i
    # Compute row start: L + i * n
    movl    %esi, %eax
    movq    %rax, %rax
    imulq   %rbx, %rax      # rax = i * n (i is non-negative, n is non-negative)
    leaq    (%r12, %rax, 8), %r8   # r8 = &L[i][0]  (each element is 8 bytes)

    # Accumulator for row i
    xorps   %xmm0, %xmm0

    # j = 0 to i (inclusive)
    xorl    %ecx, %ecx      # ecx = j
    movl    %esi, %r10d     # r10d = i (upper bound for inner loop)

.Linner_loop:
    # Load L[i][j]: L + i*n + j = r8 + j*8
    movsd   (%r8, %rcx, 8), %xmm1
    # Load x[j]: r13 + j*8
    movsd   (%r13, %rcx, 8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    incl    %ecx
    cmpl    %r10d, %ecx
    jle     .Linner_loop

    # Store y[i]
    movsd   %xmm0, (%r14, %rsi, 8)

    # Next i
    incl    %esi
    cmpl    %ebx, %esi
    jl      .Louter_loop

.Lret:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmv, .-trmv
