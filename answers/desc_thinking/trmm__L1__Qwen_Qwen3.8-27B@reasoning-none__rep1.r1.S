	.text
	.globl trmm
	.type trmm, @function

trmm:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    # Arguments (System V x86-64):
    # %rdi = m
    # %rsi = n
    # %xmm0 = alpha
    # %rdx = A (pointer)
    # %rcx = B (pointer)

    movq    %rdi, %r11      # r11 = m
    movq    %rsi, %r10      # r10 = n
    movq    %rdx, %r12      # r12 = A
    movq    %rcx, %r13      # r13 = B
    movsd   %xmm0, %xmm1    # xmm1 = alpha

    # If m == 1, the sum over k is empty for i=0.
    # B[0][j] = alpha * B[0][j]
    # So we still need to scale. The general code handles this since k loop doesn't execute.

    # Loop over i from 0 to m-1
    movq    $0, %r8         # r8 = i

.Louter_loop:
    # i = %r8
    movq    %r8, %r15       # r15 = i (saved for inner loops)

    # Loop over j from 0 to n-1
    movq    $0, %r9         # r9 = j

.Linner_loop_j:
    # r15 = i, r9 = j
    # Load B[i][j]: offset = i * n + j
    movq    %r10, %rax
    imulq   %r15, %rax      # rax = i * n
    addq    %r9, %rax       # rax = i * n + j
    leaq    (%r13, %rax, 8), %rax
    movsd   (%rax), %xmm0   # xmm0 = B[i][j]

    # Initialize sum = B[i][j]
    movsd   %xmm0, %xmm2

    # k starts at i+1
    leaq    1(%r15), %r14   # r14 = k = i + 1
    cmpq    %r11, %r14
    jge     .Lstore_result   # if k >= m, no terms in sum

.Lk_loop:
    # r15 = i, r14 = k
    # A[k][i]: offset = k * m + i
    movq    %r11, %rax
    imulq   %r14, %rax      # rax = k * m
    addq    %r15, %rax      # rax = k * m + i
    leaq    (%r12, %rax, 8), %rax
    movsd   (%rax), %xmm3   # xmm3 = A[k][i]

    # B[k][j]: offset = k * n + j
    movq    %r10, %rax
    imulq   %r14, %rax      # rax = k * n
    addq    %r9, %rax       # rax = k * n + j
    leaq    (%r13, %rax, 8), %rax
    movsd   (%rax), %xmm4   # xmm4 = B[k][j]

    # sum += A[k][i] * B[k][j]
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2

    incq    %r14
    cmpq    %r11, %r14
    jl      .Lk_loop

.Lstore_result:
    # Multiply sum by alpha
    mulsd   %xmm1, %xmm2

    # Store back to B[i][j]
    movq    %r10, %rax
    imulq   %r15, %rax
    addq    %r9, %rax
    leaq    (%r13, %rax, 8), %rax
    movsd   %xmm2, (%rax)

    # Next j
    incq    %r9
    cmpq    %r10, %r9
    jl      .Linner_loop_j

    # Next i
    incq    %r8
    cmpq    %r11, %r8
    jl      .Louter_loop

    # Epilogue
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size trmm, .-trmm
