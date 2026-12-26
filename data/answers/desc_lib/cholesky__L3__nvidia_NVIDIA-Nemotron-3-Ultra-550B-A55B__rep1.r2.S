.section .text
.global cholesky
.type cholesky, @function

# long cholesky(long n, double *A)
# Compute Cholesky factorization of symmetric matrix A (n x n, row-major).
# Overwrites lower triangle (including diagonal) with L, leaves upper triangle unchanged.
# Returns 0 on success, or k+1 for smallest k where leading (k+1)x(k+1) block is not positive definite.

cholesky:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx        # rbx = n
    movq    %rsi, %r12        # r12 = base pointer A

    # Row stride in bytes = n * 8
    movq    %rbx, %rbp
    shlq    $3, %rbp          # rbp = n * 8

    xorq    %r13, %r13        # k = 0
    movq    %r12, %rdi        # rdi = row_k (pointer to start of row k)

outer_loop:
    cmpq    %r13, %rbx
    je      success           # k == n -> done

    # Compute sum_{j=0}^{k-1} L_{kj}^2
    xorpd   %xmm0, %xmm0      # sum = 0.0 (for all k, including k=0)
    testq   %r13, %r13
    jz      compute_diag      # if k == 0, sum = 0

    xorq    %r15, %r15        # j = 0
sum_sq_loop:
    movsd   (%rdi, %r15, 8), %xmm1   # L_{kj}
    mulsd   %xmm1, %xmm1             # square
    addsd   %xmm1, %xmm0             # accumulate
    incq    %r15
    cmpq    %r15, %r13
    jne     sum_sq_loop

compute_diag:
    # Load original A_{kk}
    movsd   (%rdi, %r13, 8), %xmm1   # A_{kk}
    subsd   %xmm0, %xmm1             # A_{kk} - sum
    # Check if <= 0 or NaN
    xorpd   %xmm0, %xmm0             # 0.0
    ucomisd %xmm0, %xmm1             # compare value (in xmm1) with 0 (in xmm0)
    jbe     not_positive_definite    # CF=1 or ZF=1 -> value <= 0
    jp      not_positive_definite    # PF=1 -> unordered (NaN)

    sqrtsd  %xmm1, %xmm1             # sqrt
    movsd   %xmm1, (%rdi, %r13, 8)   # store L_{kk}

    # Off-diagonal elements for rows i = k+1 .. n-1
    leaq    1(%r13), %r14            # i = k+1
    cmpq    %r14, %rbx
    jbe     update_row_k             # no off-diagonals if k == n-1

    # row_i = row_k + row_stride
    leaq    (%rdi, %rbp), %rsi       # rsi = row_i
    # L_{kk} is in %xmm1

off_diag_loop:
    # Compute sum_{j=0}^{k-1} L_{ij} * L_{kj}
    xorpd   %xmm0, %xmm0             # sum = 0.0
    testq   %r13, %r13
    jz      compute_Lik              # if k == 0, sum = 0

    xorq    %r15, %r15               # j = 0
dot_loop:
    movsd   (%rsi, %r15, 8), %xmm2   # L_{ij}
    movsd   (%rdi, %r15, 8), %xmm3   # L_{kj}
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    incq    %r15
    cmpq    %r15, %r13
    jne     dot_loop

compute_Lik:
    # Load original A_{ik} (lower triangle, i>k)
    movsd   (%rsi, %r13, 8), %xmm2   # A_{ik}
    subsd   %xmm0, %xmm2             # A_{ik} - sum
    divsd   %xmm1, %xmm2             # divide by L_{kk}
    movsd   %xmm2, (%rsi, %r13, 8)   # store L_{ik}

    # Next row
    incq    %r14
    addq    %rbp, %rsi               # row_i += row_stride
    cmpq    %r14, %rbx
    jne     off_diag_loop

update_row_k:
    incq    %r13                     # k++
    addq    %rbp, %rdi               # row_k += row_stride
    jmp     outer_loop

not_positive_definite:
    movq    %r13, %rax
    incq    %rax                     # return k+1
    jmp     cleanup

success:
    xorq    %rax, %rax               # return 0

cleanup:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size cholesky, .-cholesky
