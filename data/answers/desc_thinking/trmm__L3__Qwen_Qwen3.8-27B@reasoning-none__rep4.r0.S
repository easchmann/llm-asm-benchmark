# trmm: B <- alpha * A^T * B
# A is m x m unit lower triangular (row-major), B is m x n (row-major)
# Result B[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B[k][j]
#
# Calling convention (System V, x86-64):
#   rdi = m
#   rsi = n
#   xmm0 = alpha
#   rdx = A (const double*)
#   rcx = B (double*)
#
# A[i*m + j] = element (i,j)
# B[i*n + j] = element (i,j)

    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movsd   %xmm0, 0(%rbp)      # save alpha
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B

    # Loop over columns j = 0 .. n-1
    xorq    %rax, %rax          # rax = j

L_col_loop:
    cmpq    %rax, %r13
    jge     L_done

    # For column j of B, compute all rows:
    # result[i] = alpha * sum_{k=i}^{m-1} A[k*m + i] * B[k*n + j]
    #
    # We iterate i from m-1 down to 0.
    # For each i, we need:
    #   sum = 0
    #   for k = i to m-1:
    #       sum += A[k*m + i] * B[k*n + j]
    #   B[i*n + j] = alpha * sum

    # Set up i = m-1
    movq    %r12, %rcx          # rcx = i (will iterate down)
    decq    %rcx                # i = m-1

    # For each i, iterate k from i to m-1
    # We'll use a simple loop.

    movq    %r15, %r11          # save B pointer in r11 (but we'll compute offsets)

L_i_loop:
    # i is in rcx
    # Check if i < 0 -> done
    cmpq    $0, %rcx
    jl      L_next_col

    # Compute sum for row i, column j
    # sum = sum_{k=i}^{m-1} A[k*m + i] * B[k*n + j]

    # Initialize sum in xmm register
    xorpd   %xmm0, %xmm0

    # k goes from i (rcx) to m-1
    movq    %rcx, %rdx          # k = i
    movq    %r12, %r8           # m (for comparison)

    # Precompute: 
    # A[k*m + i] address = r14 + (k*m + i) * 8
    # B[k*n + j] address = r15 + (k*n + j) * 8

    # For efficiency, note that as k increments by 1:
    #   A offset increases by m*8
    #   B offset increases by n*8

    # Let's set up incremental pointers
    # A_ptr for k=i: A + (i*m + i) * 8 = A + i*(m+1)*8? No:
    # A[i*m + i] -> offset = i*m + i = i*(m+1)? No, it's i*m + i.
    # Actually A[k*m + i] with k=i: offset = i*m + i
    # B[k*n + j] with k=i: offset = i*n + j

    # Let's just compute the base addresses for k=i
    movq    %rcx, %rdx          # rdx = k = i
    imulq   %r12, %rdx          # rdx = i * m
    addq    %rcx, %rdx          # rdx = i*m + i
    salq    $3, %rdx            # rdx = (i*m + i) * 8
    leaq    (%r14, %rdx), %rdx  # rdx = &A[i*m + i]

    movq    %rcx, %r9
    imulq   %r13, %r9           # r9 = i * n
    addq    %rax, %r9           # r9 = i*n + j
    salq    $3, %r9             # r9 = (i*n + j) * 8
    leaq    (%r15, %r9), %r9    # r9 = &B[i*n + j]

    # Now loop k from i to m-1
    # A_ptr starts at rdx, increments by m*8 each step
    # B_ptr starts at r9, increments by n*8 each step

    movq    %rcx, %r10          # r10 = k (current)

L_k_loop:
    cmpq    %r8, %r10           # k < m?
    jge     L_k_done

    # Load A[k*m + i] and B[k*n + j]
    movsd   (%rdx), %xmm1
    movsd   (%r9),  %xmm2

    # Multiply and accumulate
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    # Increment pointers
    # A next: + m*8
    movq    %r12, %rdi
    salq    $3, %rdi
    addq    %rdi, %rdx

    # B next: + n*8
    movq    %r13, %rdi
    salq    $3, %rdi
    addq    %rdi, %r9

    # k++
    incq    %r10
    jmp     L_k_loop

L_k_done:
    # xmm0 = sum
    # Multiply by alpha
    # Load alpha
    movsd   0(%rbp), %xmm1
    mulsd   %xmm1, %xmm0

    # Store to B[i*n + j]
    # The address is r9 - (n*8) since we advanced one extra step
    # Actually let's just recompute: B[i*n + j]
    # Or: subtract n*8 from current r9
    movq    %r13, %rdi
    salq    $3, %rdi
    subq    %rdi, %r9
    movsd   %xmm0, (%r9)

    # i--
    decq    %rcx
    jmp     L_i_loop

L_next_col:
    # j++
    incq    %rax
    jmp     L_col_loop

L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size trmm, .-trmm
