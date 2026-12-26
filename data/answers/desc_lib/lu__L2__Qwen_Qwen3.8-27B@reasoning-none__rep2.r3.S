# x86-64 Linux, System V ABI
# long lu(long n, double *A, long *ipiv)
# Arguments: %rdi = n, %rsi = A (double*), %rdx = ipiv (long*)
# Return: %rax

.text
.globl lu
.type lu, @function

lu:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = A
    movq    %rdx, %r14          # r14 = ipiv

    # If n == 0, return 0
    testq   %r12, %r12
    je      .Lret_zero

    # k loop: k = 0 to n-1
    movq    $0, %r8             # k

.Lk_loop:
    # Find pivot: ipiv_k = smallest i >= k with |A[i][k]| = max_{i' >= k} |A[i'][k]|
    # We use squared comparison to avoid sqrt/abs complexity

    movq    %r8, %r10           # r10 = pivot_row = k (initial best)

    # Load A[k][k], square it
    movq    %r8, %rax
    imulq   %r12, %rax          # rax = k * n
    leaq    (%r13, %rax), %rax
    leaq    (%rax, %r8, 8), %rax
    movsd   (%rax), %xmm0       # xmm0 = A[k][k]
    mulsd   %xmm0, %xmm0        # xmm0 = A[k][k]^2
    movapd  %xmm0, %xmm1        # xmm1 = best_sq = |A[k][k]|^2

    # Iterate i from k+1 to n-1
    movq    %r8, %r9
    addq    $1, %r9             # r9 = i = k+1
    cmpq    %r12, %r9
    jae     .Lpivot_done

.Lfind_pivot:
    # Load A[i][k]
    movq    %r9, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax), %rax
    leaq    (%rax, %r8, 8), %rax
    movsd   (%rax), %xmm2       # xmm2 = A[i][k]
    mulsd   %xmm2, %xmm2        # xmm2 = A[i][k]^2

    # Compare xmm2 > xmm1 (strictly greater)
    comisd  %xmm1, %xmm2
    ja      .Lupdate_pivot
    jnp     .Lnext_i_find       # if not above (<= or unordered), skip

.Lupdate_pivot:
    movq    %r9, %r10           # r10 = pivot_row = i
    movapd  %xmm2, %xmm1        # xmm1 = best_sq

.Lnext_i_find:
    addq    $1, %r9
    cmpq    %r12, %r9
    jb      .Lfind_pivot

.Lpivot_done:
    # r10 = pivot_row
    # Check if pivot is zero: if xmm1 == 0.0 (since xmm1 = |A[pivot_row][k]|^2)
    xorpd   %xmm4, %xmm4        # xmm4 = 0.0
    ucomisd %xmm4, %xmm1
    jne     .Lpivot_nonzero     # if not equal and not unordered
    jp      .Lpivot_zero        # if unordered (NaN), treat as zero
    je      .Lpivot_zero        # if equal, it's zero

.Lpivot_zero:
    # Set ipiv[k] = pivot_row
    movq    %r8, %rax
    movq    %r10, (%r14, %rax, 8)

    # Return k+1
    movq    %r8, %rax
    addq    $1, %rax
    jmp     .Lret_cleanup

.Lpivot_nonzero:
    # Set ipiv[k] = pivot_row
    movq    %r8, %rax
    movq    %r10, (%r14, %rax, 8)

    # If pivot_row != k, swap rows k and pivot_row
    cmpq    %r8, %r10
    je      .Ldo_elim

    # Swap: for j = 0 to n-1
    movq    $0, %r9
.Lswap:
    cmpq    %r12, %r9
    jae     .Ldo_elim

    # &A[k][j]
    movq    %r8, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax), %rax
    leaq    (%rax, %r9, 8), %rax   # rax = &A[k][j]

    # &A[pivot_row][j]
    movq    %r10, %rbx
    imulq   %r12, %rbx
    leaq    (%r13, %rbx), %rbx
    leaq    (%rbx, %r9, 8), %rbx   # rbx = &A[pivot_row][j]

    movsd   (%rax), %xmm5
    movsd   (%rbx), %xmm6
    movsd   %xmm5, (%rbx)
    movsd   %xmm6, (%rax)

    addq    $1, %r9
    jmp     .Lswap

.Ldo_elim:
    # Load pivot A[k][k]
    movq    %r8, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax), %rax
    leaq    (%rax, %r8, 8), %rax
    movsd   (%rax), %xmm7       # xmm7 = A[k][k] (pivot)

    # For i = k+1 to n-1
    movq    %r8, %r9
    addq    $1, %r9
    cmpq    %r12, %r9
    jae     .Lnext_k

.Lelim_i:
    # Load A[i][k]
    movq    %r9, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax), %rax
    leaq    (%rax, %r8, 8), %rax
    movsd   (%rax), %xmm5       # xmm5 = A[i][k]

    # factor = A[i][k] / A[k][k]
    divsd   %xmm7, %xmm5        # xmm5 = factor
    movapd  %xmm5, %xmm8        # xmm8 = factor (saved copy)

    # Store A[i][k] = factor
    movsd   %xmm5, (%rax)

    # For j = k+1 to n-1: A[i][j] -= factor * A[k][j]
    movq    %r8, %r10
    addq    $1, %r10
    cmpq    %r12, %r10
    jae     .Lnext_i_elim

.Lelim_j:
    # &A[k][j]
    movq    %r8, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax), %rax
    leaq    (%rax, %r10, 8), %rax
    movsd   (%rax), %xmm6       # xmm6 = A[k][j]

    # &A[i][j]
    movq    %r9, %rbx
    imulq   %r12, %rbx
    leaq    (%r13, %rbx), %rbx
    leaq    (%rbx, %r10, 8), %rbx
    movsd   (%rbx), %xmm0       # xmm0 = A[i][j]

    # A[i][j] -= factor * A[k][j]
    movapd  %xmm8, %xmm5        # restore factor into xmm5
    mulsd   %xmm6, %xmm5        # xmm5 = factor * A[k][j]
    subsd   %xmm5, %xmm0        # xmm0 = A[i][j] - factor*A[k][j]
    movsd   %xmm0, (%rbx)

    addq    $1, %r10
    cmpq    %r12, %r10
    jb      .Lelim_j

.Lnext_i_elim:
    addq    $1, %r9
    cmpq    %r12, %r9
    jb      .Lelim_i

.Lnext_k:
    addq    $1, %r8
    cmpq    %r12, %r8
    jb      .Lk_loop

    # Done, return 0
    xorl    %eax, %eax
    jmp     .Lret_cleanup

.Lret_zero:
    xorl    %eax, %eax

.Lret_cleanup:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size lu, .-lu
