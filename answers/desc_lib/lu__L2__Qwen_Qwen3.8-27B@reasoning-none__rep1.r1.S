	.text
	.globl lu
	.p2align 4

/*
 * long lu(long n, double *A, long *ipiv)
 *
 * Arguments (System V x86-64):
 *   rdi = n
 *   rsi = A (double*)
 *   rdx = ipiv (long*)
 *
 * Returns in rax.
 *
 * Memory layout:
 *   A is n x n, row-major. A[i*n + j] = A + 8*(i*n + j)
 *   ipiv is an array of n 64-bit integers.
 *
 * Algorithm:
 *   For k = 0 to n-1:
 *     Find pivot index p = smallest i >= k such that |A[i][k]| is maximum
 *       among i' >= k. If all are zero, p = k and pivot = 0.
 *     ipiv[k] = p
 *     If pivot == 0: return k+1
 *     Swap rows k and p (from column k to n-1)
 *     For i = k+1 to n-1:
 *       A[i][k] /= A[k][k]
 *       For j = k+1 to n-1:
 *         A[i][j] -= A[i][k] * A[k][j]
 *   Return 0
 */

lu:
    movq    %rdi, %r8          # r8 = n
    movq    %rsi, %r9          # r9 = A
    movq    %rdx, %r10         # r10 = ipiv

    cmpq    $0, %r8
    jle     .Ldone             # n should be >= 1, but just in case

    # We'll use:
    #   r8 = n
    #   r9 = A
    #   r10 = ipiv
    #   r11 = k (loop variable)
    #   r12 = stride = n * 8 (bytes per row)
    #   r13 = temp
    #   r14 = temp
    #   r15 = temp
    #   rax, rcx, rdx are used as temporaries
    #
    # For computing A[i][j] address:
    #   offset = 8 * (i * n + j)
    #   We compute: temp = i * n, then add j, then multiply by 8
    #   Or: we can precompute i*n in a register

    movq    %r8, %r12
    salq    $3, %r12           # r12 = n * 8 (row stride in bytes)

    xorq    %r11, %r11         # k = 0

.Louter:
    cmpq    %r8, %r11
    jge     .Ldone

    # Find pivot in column k: find smallest i >= k with max |A[i][k]|
    # Start with i = k
    # Address of A[k][k] = A + 8*(k*n + k)
    movq    %r11, %rax
    imulq   %r8, %rax          # rax = k * n
    addq    %r11, %rax         # rax = k * n + k
    salq    $3, %rax           # rax = 8 * (k*n + k) = offset of A[k][k]
    addq    %r9, %rax          # rax = &A[k][k]
    movsd   (%rax), %xmm0      # xmm0 = A[k][k]

    # Get absolute value of A[k][k]
    # Mask out sign bit: 0x7FFFFFFFFFFFFFFF
    movabsq $0x7FFFFFFFFFFFFFFF, %rcx
    movq    %rcx, %xmm1        # xmm1 = mask as double bits
    movsd   %xmm0, %xmm2
    andpd   %xmm1, %xmm2       # xmm2 = |A[k][k]|

    # Now find max among i = k+1 to n-1
    movq    %r11, %r13         # r13 = best index, initially k
    movsd   %xmm2, %xmm0       # xmm0 = current max |A[best][k]|

    lea     1(%r11), %r14      # i = k+1
    cmpq    %r8, %r14
    jge     .Lfound_pivot      # no more rows

.Lfind_pivot:
    # r14 = current row index i
    # Address of A[i][k] = A + 8*(i*n + k)
    movq    %r14, %rax
    imulq   %r8, %rax          # rax = i * n
    addq    %r11, %rax         # rax = i * n + k
    salq    $3, %rax           # rax = 8*(i*n + k)
    addq    %r9, %rax          # rax = &A[i][k]
    movsd   (%rax), %xmm2      # xmm2 = A[i][k]

    # Compute |A[i][k]|
    movsd   %xmm2, %xmm3
    andpd   %xmm1, %xmm3       # xmm3 = |A[i][k]|

    # Compare: is xmm3 > xmm0?
    ucomisd %xmm0, %xmm3
    jbe     .Lnext_row         # if xmm3 <= xmm0 (or unordered), don't update

    # Update best
    movq    %r14, %r13
    movsd   %xmm3, %xmm0

.Lnext_row:
    incq    %r14
    cmpq    %r8, %r14
    jl      .Lfind_pivot

.Lfound_pivot:
    # r13 = pivot index p
    # Store ipiv[k] = p
    movq    %r13, (%r10,%r11,8)

    # Check if pivot is zero
    # xmm0 = |A[p][k]| (the max absolute value found)
    # If xmm0 == 0, all entries in column k from row k down are zero
    xorpd   %xmm3, %xmm3
    ucomisd %xmm0, %xmm3    # Compare xmm3 (0) with xmm0
    ja      .Lpivot_nonzero  # If 0 < xmm0, i.e., xmm0 > 0, then nonzero

    # Pivot is zero
    lea     1(%r11), %rax
    ret

.Lpivot_nonzero:
    # Swap rows k and r13 from column k to n-1
    # If r13 == r11, no swap needed
    cmpq    %r11, %r13
    je      .Lno_swap

    # Number of elements to swap: n - k
    lea     (%r8,%r11), %r14
    negq    %r11
    addq    %r8, %r14      # r14 = n - k

    # Compute address of A[k][k]
    # Already can recompute
    movq    %r11, %rax
    imulq   %r8, %rax      # rax = k*n
    addq    %r11, %rax     # rax = k*n + k
    salq    $3, %rax       # rax = 8*(k*n+k)
    addq    %r9, %rax      # rax = &A[k][k]
    movq    %rax, %r15     # r15 = ptr to A[k][k]

    # Compute address of A[r13][k]
    movq    %r13, %rcx
    imulq   %r8, %rcx      # rcx = p*n
    addq    %r11, %rcx     # rcx = p*n + k
    salq    $3, %rcx       # rcx = 8*(p*n+k)
    addq    %r9, %rcx      # rcx = &A[p][k]

    # Swap r14 doubles from r15 and rcx
.Lswap_loop:
    movsd   (%r15), %xmm0
    movsd   (%rcx), %xmm1
    movsd   %xmm0, (%rcx)
    movsd   %xmm1, (%r15)
    addq    $8, %r15
    addq    $8, %rcx
    decq    %r14
    jg      .Lswap_loop

.Lno_swap:
    # Perform elimination
    # Get pivot value: A[k][k] after swap
    # Recompute address of A[k][k]
    movq    %r11, %rax
    imulq   %r8, %rax
    addq    %r11, %rax
    salq    $3, %rax
    addq    %r9, %rax
    movsd   (%rax), %xmm2  # xmm2 = A[k][k] = pivot

    # i loop: from k+1 to n-1
    lea     1(%r11), %r13
    cmpq    %r8, %r13
    jge     .Lnext_k

.Linner_i:
    # r13 = i
    # Compute address of A[i][k]
    movq    %r13, %rax
    imulq   %r8, %rax      # rax = i*n
    addq    %r11, %rax     # rax = i*n + k
    salq    $3, %rax       # rax = 8*(i*n+k)
    addq    %r9, %rax      # rax = &A[i][k]

    # A[i][k] /= pivot
    # Load A[i][k], divide by pivot, store back
    movsd   (%rax), %xmm3
    divsd   %xmm2, %xmm3   # xmm3 = A[i][k] / pivot
    movsd   %xmm3, (%rax)

    # Now for j = k+1 to n-1:
    #   A[i][j] -= A[i][k] * A[k][j]
    # We have xmm3 = A[i][k] (the multiplier)
    # Compute address of A[i][k+1] and A[k][k+1]
    # A[i][k+1] is at rax + 8
    # A[k][k+1]: compute its address

    # Compute address of A[k][k] again for the row k
    movq    %r11, %rcx
    imulq   %r8, %rcx
    addq    %r11, %rcx
    salq    $3, %rcx
    addq    %r9, %rcx      # rcx = &A[k][k]
    addq    $8, %rcx       # rcx = &A[k][k+1]
    addq    $8, %rax       # rax = &A[i][k+1]

    lea     1(%r11), %r14
    cmpq    %r8, %r14
    jge     .Lnext_i

.Linner_j:
    # A[i][j] -= A[i][k] * A[k][j]
    movsd   (%rcx), %xmm1   # xmm1 = A[k][j]
    mulsd   %xmm3, %xmm1    # xmm1 = A[i][k] * A[k][j]
    movsd   (%rax), %xmm4
    subsd   %xmm1, %xmm4
    movsd   %xmm4, (%rax)

    addq    $8, %rax
    addq    $8, %rcx
    incq    %r14
    cmpq    %r8, %r14
    jl      .Linner_j

.Lnext_i:
    incq    %r13
    cmpq    %r8, %r13
    jl      .Linner_i

.Lnext_k:
    incq    %r11
    jmp     .Louter

.Ldone:
    xorq    %rax, %rax
    ret

	.section .note.GNU-stack,"",@progbits
