    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Arguments: %rdi = n, %rsi = L, %rdx = x, %rcx = y
    # We'll use:
    #   %rbx = n
    #   %r12 = L base
    #   %r13 = x base
    #   %r14 = y base
    #   %r15 = n (backup for outer loop)
    #   %rax, %rcx, %rdx, %rsi, %r8, %r9, %r10, %r11 as needed
    #   xmm registers for SSE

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
    movq    %rsi, %r12      # r12 = L
    movq    %rdx, %r13      # r13 = x
    movq    %rcx, %r14      # r14 = y
    movq    %rdi, %r15      # r15 = n (for outer loop comparison)

    testq   %rbx, %rbx
    jle     .Lret

    # Outer loop: i = 0 to n-1
    xorl    %esi, %esi      # esi = i (lower 32 bits, we only need i as int)
.Louter_loop:
    # i is in %esi
    # Compute row pointer: L + i * n
    # i * n: esi * rbx
    movl    %esi, %eax
    imulq   %rbx, %rax      # rax = i * n (as 64-bit, since esi is non-negative and n is non-negative)
    leaq    (%r12, %rax), %r8   # r8 = &L[i][0]

    # Inner loop: j = 0 to i
    # Accumulate in xmm0
    xorps   %xmm0, %xmm0

    # j from 0 to i
    # If i == 0, just one iteration
    # Use %ecx = j
    xorl    %ecx, %ecx
    # upper = i, which is in %esi
    testl   %esi, %esi
    jle     .Lskip_inner   # if i < 0 (shouldn't happen), skip

.Linner_loop:
    # Load L[i][j]: from r8 + j*8
    # j is in %ecx
    movsd   (%r8, %rcx, 8), %xmm1
    # Load x[j]: from r13 + j*8
    movsd   (%r13, %rcx, 8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    incl    %ecx
    cmpl    %esi, %ecx
    jle     .Linner_loop

.Lskip_inner:
    # Store y[i] = xmm0
    # y + i*8: r14 + esi*8
    movsd   %xmm0, (%r14, %rsi, 8)

    # Increment i
    incl    %esi
    cmpl    %r15d, %esi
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
