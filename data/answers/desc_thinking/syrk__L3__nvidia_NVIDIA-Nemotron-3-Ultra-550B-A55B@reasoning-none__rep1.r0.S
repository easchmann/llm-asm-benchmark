.section .text
.global syrk
.type syrk, @function
syrk:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Argument assignment:
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta
    # rdx = C, rcx = A

    movq    %rdi, %r8          # r8 = n
    movq    %rsi, %r9          # r9 = m
    movapd  %xmm0, %xmm7       # xmm7 = alpha
    movapd  %xmm1, %xmm8       # xmm8 = beta
    movq    %rdx, %r10         # r10 = C
    movq    %rcx, %r11         # r11 = A

    # Precompute constant 8 (element size) and strides
    movq    $8, %rax
    imulq   %r8, %rax          # rax = n * 8 = row_stride_C
    movq    %rax, %r12         # r12 = row_stride_C
    imulq   %r9, %rax          # rax = n * m * 8 (not needed, but rax = m * 8 * n? No)
    # Actually, row_stride_A = m * 8
    movq    %r9, %r13
    shlq    $3, %r13           # r13 = m * 8 = row_stride_A

    # Initialize i = 0
    xorq    %r14, %r14         # r14 = i

.loop_i:
    cmpq    %r8, %r14
    jge     .end_i

    # Calculate base pointers for row i
    # C_row_i = C + i * row_stride_C
    # A_row_i = A + i * row_stride_A
    movq    %r14, %rax
    imulq   %r12, %rax         # rax = i * row_stride_C
    leaq    (%r10, %rax), %r15 # r15 = C_row_i

    movq    %r14, %rax
    imulq   %r13, %rax         # rax = i * row_stride_A
    leaq    (%r11, %rax), %rbx # rbx = A_row_i

    # Initialize j = 0
    xorq    %rdi, %rdi         # rdi = j

.loop_j:
    cmpq    %r14, %rdi
    jg      .end_j             # if j > i, break (only lower triangle)

    # Load C[i][j]
    movsd   (%r15, %rdi, 8), %xmm0

    # Multiply by beta
    mulsd   %xmm8, %xmm0       # xmm0 = beta * C[i][j]

    # Initialize sum = 0
    xorpd   %xmm1, %xmm1       # xmm1 = sum (lower 64 bits used)

    # Initialize k = 0
    xorq    %rsi, %rsi         # rsi = k

    # Loop over k with step 2 (process 2 elements per iteration)
.loop_k:
    cmpq    %r9, %rsi
    jge     .end_k_vector      # if k >= m, exit vector loop

    # Check if we can process 2 elements
    leaq    2(%rsi), %rax
    cmpq    %r9, %rax
    jg      .end_k_vector      # if k+1 >= m, exit vector loop

    # Load A[i][k] and A[i][k+1]
    movupd  (%rbx, %rsi, 8), %xmm2   # xmm2 = [A[i][k], A[i][k+1]]

    # Calculate A[j] row pointer
    movq    %rdi, %rax
    imulq   %r13, %rax         # rax = j * row_stride_A
    leaq    (%r11, %rax), %rbp # rbp = A_row_j

    # Load A[j][k] and A[j][k+1]
    movupd  (%rbp, %rsi, 8), %xmm3   # xmm3 = [A[j][k], A[j][k+1]]

    # Multiply: xmm2 * xmm3
    mulpd   %xmm3, %xmm2       # xmm2 = [A[i][k]*A[j][k], A[i][k+1]*A[j][k+1]]

    # Add to sum
    addpd   %xmm2, %xmm1       # xmm1 += xmm2

    addq    $2, %rsi
    jmp     .loop_k

.end_k_vector:
    # Horizontal add of xmm1 to get scalar sum
    haddpd  %xmm1, %xmm1       # xmm1[0] = sum of products

    # Handle remaining k if m is odd
    cmpq    %r9, %rsi
    jge     .end_k_scalar

    # Load A[i][k]
    movsd   (%rbx, %rsi, 8), %xmm2

    # Calculate A[j] row pointer (reuse rbp calculation)
    movq    %rdi, %rax
    imulq   %r13, %rax
    leaq    (%r11, %rax), %rbp

    # Load A[j][k]
    movsd   (%rbp, %rsi, 8), %xmm3

    # Multiply and add
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

.end_k_scalar:
    # Multiply sum by alpha
    mulsd   %xmm7, %xmm1       # xmm1 = alpha * sum

    # Add to beta * C[i][j]
    addsd   %xmm1, %xmm0       # xmm0 = beta*C[i][j] + alpha*sum

    # Store result
    movsd   %xmm0, (%r15, %rdi, 8)

    # Next j
    incq    %rdi
    jmp     .loop_j

.end_j:
    # Next i
    incq    %r14
    jmp     .loop_i

.end_i:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size syrk, .-syrk
