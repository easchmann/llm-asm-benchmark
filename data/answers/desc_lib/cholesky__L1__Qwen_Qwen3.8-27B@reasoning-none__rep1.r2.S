    .text
    .globl cholesky
    .type cholesky, @function

cholesky:
    # rdi = n
    # rsi = A
    # returns: 0 on success, j+1 on failure

    # Save callee-saved registers we use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r12 = n
    movq    %rdi, %r12
    # r13 = A base pointer
    movq    %rsi, %r13

    # We'll iterate over columns j from 0 to n-1
    # j is in %r14

    xorq    %r14, %r14       # j = 0

    # Precompute zero for comparisons
    xorps   %xmm0, %xmm0     # xmm0 = 0.0

.outer_loop:
    cmpq    %r14, %r12
    je      .done

    # r14 = j
    # Compute d = A[j][j] - sum_{k=0}^{j-1} A[j][k]^2
    # A[j][j] is at offset j*n + j = j*(n+1)

    # Load A[j][j]
    movq    %r14, %rax
    leaq    1(%r12), %rcx      # n + 1
    imulq   %rcx, %rax         # rax = j * (n+1)
    addq    %r13, %rax         # rax = &A[j][j]
    movsd   (%rax), %xmm1      # xmm1 = A[j][j]

    # Now compute sum of A[j][k]^2 for k = 0 to j-1
    # If j == 0, sum is 0
    testq   %r14, %r14
    je      .sum_done

    # Sum: iterate k from 0 to j-1
    # A[j][k] is at offset j*n + k
    # Let's compute base = A + j*n
    movq    %r14, %rax
    imulq   %r12, %rax
    addq    %r13, %rax         # rax = A + j*n = &A[j][0]

    xorps   %xmm2, %xmm2       # xmm2 = 0.0 (accumulator)
    xorq    %r15, %r15         # k = 0

.sum_loop:
    cmpq    %r15, %r14
    je      .sum_done
    # Load A[j][k] at offset k*8 from rax
    movq    %r15, %rcx
    salq    $3, %rcx           # rcx = k*8
    addq    %rax, %rcx         # rcx = &A[j][k]
    movsd   (%rcx), %xmm3
    # xmm2 += xmm3^2
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    incq    %r15
    jmp     .sum_loop

.sum_done:
    # d = A[j][j] - sum
    movsd   %xmm1, %xmm3
    subsd   %xmm2, %xmm3       # xmm3 = d

    # Check if d > 0
    # We need to check if d > 0. If not (d <= 0 or NaN), return j+1
    # ucomisd sets CF if unordered or dest < source
    # We want to know if xmm3 (d) > 0
    # Compare xmm3 with 0: if xmm3 > 0, CF=0, ZF=0, PF=0
    # If xmm3 <= 0 or NaN, CF=1
    ucomisd %xmm0, %xmm3       # compare xmm3 (d) with xmm0 (0)
    ja      .positive_d
    # Not (d > 0), so return j+1
    leaq    1(%r14), %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.positive_d:
    # A[j][j] = sqrt(d)
    sqrtsd  %xmm3, %xmm3
    # Store back to A[j][j]
    movq    %r14, %rax
    leaq    1(%r12), %rcx
    imulq   %rcx, %rax
    addq    %r13, %rax
    movsd   %xmm3, (%rax)

    # Save A[j][j] (the sqrt value) for use in the row loop
    movsd   %xmm3, %xmm5       # xmm5 = A[j][j] after sqrt

    # Now for each row i from j+1 to n-1:
    #   A[i][j] = (A[i][j] - sum_{k=0}^{j-1} A[i][k] * A[j][k]) / A[j][j]
    # i goes from j+1 to n-1

    leaq    1(%r14), %r15      # i = j+1
    cmpq    %r15, %r12
    je      .next_j

.row_loop:
    # i is in %r15, j is in %r14
    # Compute A[i][j]: offset = i*n + j
    movq    %r15, %rax
    imulq   %r12, %rax
    movq    %r14, %rcx
    addq    %rcx, %rax         # rax = i*n + j
    addq    %r13, %rax         # rax = &A[i][j]
    movsd   (%rax), %xmm1      # xmm1 = A[i][j]

    # Now compute sum_{k=0}^{j-1} A[i][k] * A[j][k]
    # If j == 0, sum is 0
    testq   %r14, %r14
    je      .row_sum_done

    # Compute base for row i: A + i*n
    movq    %r15, %rax
    imulq   %r12, %rax
    addq    %r13, %rax         # rax = A + i*n = &A[i][0]

    # Compute base for row j: A + j*n
    movq    %r14, %rcx
    imulq   %r12, %rcx
    addq    %r13, %rcx         # rcx = A + j*n = &A[j][0]

    xorps   %xmm2, %xmm2       # accumulator = 0
    xorq    %rbx, %rbx         # k = 0

.row_sum_loop:
    cmpq    %rbx, %r14
    je      .row_sum_done
    # Load A[i][k]: at rax + k*8
    movq    %rbx, %rdi
    salq    $3, %rdi
    addq    %rax, %rdi         # rdi = &A[i][k]
    movsd   (%rdi), %xmm3
    # Load A[j][k]: at rcx + k*8
    movq    %rbx, %rsi
    salq    $3, %rsi
    addq    %rcx, %rsi         # rsi = &A[j][k]
    movsd   (%rsi), %xmm4
    # accumulator += A[i][k] * A[j][k]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    incq    %rbx
    jmp     .row_sum_loop

.row_sum_done:
    # A[i][j] = (A[i][j] - sum) / A[j][j]
    # xmm1 = A[i][j], xmm2 = sum, xmm5 = A[j][j]
    subsd   %xmm2, %xmm1
    divsd   %xmm5, %xmm1
    # Store back to A[i][j]
    movq    %r15, %rax
    imulq   %r12, %rax
    movq    %r14, %rcx
    addq    %rcx, %rax         # rax = i*n + j
    addq    %r13, %rax
    movsd   %xmm1, (%rax)

    incq    %r15
    cmpq    %r15, %r12
    je      .next_j
    jmp     .row_loop

.next_j:
    incq    %r14
    jmp     .outer_loop

.done:
    xorl    %eax, %eax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
