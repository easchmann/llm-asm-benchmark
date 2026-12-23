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
 *     Swap rows k and p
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

    movq    %r8, %r12
    salq    $3, %r12           # r12 = n * 8 (row stride in bytes)

    xorq    %r11, %r11         # k = 0

.Louter:
    cmpq    %r8, %r11
    jge     .Ldone

    # Find pivot in column k: find smallest i >= k with max |A[i][k]|
    # Start with i = k
    movq    %r11, %r13         # r13 = best index, initially k
    movsd   (%r9,%r12,%r13), %xmm0   # xmm0 = A[k][k]
    # Get absolute value
    movsd   %xmm0, %xmm1
    # Compute absolute value: we can use a mask to clear the sign bit
    # Or use a comparison trick. Let's use a simple method:
    # Actually, for doubles, we can clear the sign bit by AND with 0x7FFFFFFFFFFFFFFF
    movq    $0x7FFFFFFFFFFFFFFF, %r14
    movq    %r14, %xmm1        # Load the mask into xmm1 as double
    andpd   %xmm1, %xmm0       # xmm0 = |A[k][k]|
    # Now find max among i = k+1 to n-1
    lea     1(%r11), %r14      # i = k+1
    cmpq    %r8, %r14
    jge     .Lfound_pivot      # no more rows

.Lfind_pivot:
    # Compare |A[r14][k]| with current max in xmm0
    # r14 = current row index i
    movsd   (%r9,%r12,%r14), %xmm2   # xmm2 = A[i][k]
    movsd   %xmm2, %xmm3
    andpd   %xmm1, %xmm3       # xmm3 = |A[i][k]|
    # Compare: is xmm3 > xmm0?
    # If |A[i][k]| > |A[best][k]|, update best = i
    ucomisd %xmm0, %xmm3
    jbe     .Lnext_row         # if xmm3 <= xmm0 (or unordered), don't update
    # Update best
    movq    %r14, %r13
    movsd   %xmm3, %xmm0
    # Fall through to next row

.Lnext_row:
    incq    %r14
    cmpq    %r8, %r14
    jl      .Lfind_pivot

.Lfound_pivot:
    # r13 = pivot index p
    # Store ipiv[k] = p
    movq    %r13, (%r10,%r11,8)

    # Check if pivot is zero
    movsd   (%r9,%r12,%r11), %xmm2   # A[k][k] (original, before any swap)
    # Actually, we need to check if the pivot element is zero.
    # The pivot element is A[p][k] where p = r13.
    # But we already know from the search: if all were zero, the max would be 0.
    # Let's just check if the element at position (r13, k) is zero.
    # But actually, if the max absolute value is 0, then all are 0.
    # Let's reload and check.
    movsd   (%r9,%r12,%r13), %xmm2   # xmm2 = A[p][k]
    comisd  %xmm2, %xmm2             # Compare with itself? No.
    # Better: check if xmm0 (which holds |A[p][k]|) is zero
    # xmm0 was last set to |A[best][k]|
    # If best == k, xmm0 = |A[k][k]|
    # If best != k, xmm0 = |A[best][k]| which was updated
    # But we might have lost track. Let's just reload.
    # Actually, let's use a cleaner approach.
    # Reload the pivot element and check if it's zero.
    # A[p][k] is at A + 8*(p*n + k) = r9 + r12*p + 8*k
    # But wait, A is row-major with stride n, so A[p][k] = A + 8*(p*n + k)
    # = A + r12*p + 8*k
    # We have r12 = 8*n, so A + r12*r13 + 8*r11

    # Let me just compute the address properly.
    # Address of A[r13][r11] = r9 + r12 * r13 + 8 * r11
    # But r12 is already 8*n, and we want 8*(r13*n + r11) = r12*r13 + 8*r11

    # Hmm, this is getting complicated. Let me restructure.
    # Actually, the pivot value is what we tracked in xmm0 during the search.
    # But we need to be careful. Let me just check if the max absolute value is 0.
    # We can do: if xmm0 == 0, then pivot is 0.

    # But xmm0 might not be reliable if we didn't update it correctly.
    # Let me re-examine the find_pivot logic.
    # Initially: xmm0 = |A[k][k]|, r13 = k
    # For each i > k: if |A[i][k]| > xmm0, then xmm0 = |A[i][k]|, r13 = i
    # So at the end, xmm0 = |A[r13][k]| which is the pivot's absolute value.
    # So we can check if xmm0 == 0.

    # Compare xmm0 with 0
    ucomisd %xmm0, %xmm0    # This always returns false for equality test... 
    # Let me use a proper zero check.
    # Set zero in a register
    xorpd   %xmm3, %xmm3
    ucomisd %xmm0, %xmm3    # Compare xmm3 (0) with xmm0: is 0 < xmm0?
    ja      .Lpivot_nonzero  # If xmm0 > 0, then nonzero
    # If we're here, xmm0 <= 0, which means xmm0 == 0 (since abs >= 0)
    # So pivot is zero
    lea     1(%r11), %rax
    ret

.Lpivot_nonzero:
    # Swap rows k and r13 in the matrix, from column k to n-1
    # Actually, we need to swap the entire rows from column k onwards.
    # But in the factorization, we only need to swap from column k to n-1.
    # Columns 0 to k-1 have already been processed (L part), and they should
    # NOT be swapped because L is being formed in-place and we don't want to
    # mess up the already-computed multipliers. Wait, actually in standard
    # LU with partial pivoting, we swap the full rows of the remaining
    # unprocessed part, i.e., from column k to n-1.

    # If r13 == r11, no swap needed.
    cmpq    %r11, %r13
    je      .Lno_swap

.Lswap_rows:
    # Swap A[k][j] and A[r13][j] for j = k to n-1
    # Number of elements to swap: n - k
    lea     (%r8,%r11), %r14
    negq    %r11
    addq    %r8, %r14      # r14 = n - k
    # r14 = number of columns to swap

    # Address of A[k][k] = r9 + r12*r11 + 8*r11 = r9 + 8*r11*(n+1)
    # Address of A[r13][k] = r9 + r12*r13 + 8*r11

    # Let's use pointers
    # ptr1 = A + 8*(r11*n + r11) = r9 + 8*r11*(n+1)
    # ptr2 = A + 8*(r13*n + r11) = r9 + 8*(r13*n + r11)

    # Compute offsets
    # off1 = 8 * (r11 * (n + 1))
    # off2 = 8 * (r13 * n + r11)

    # Let's just compute the addresses
    # off1 = r12 * r11 + 8 * r11 = 8*n*r11 + 8*r11 = 8*r11*(n+1)
    movq    %r11, %r15
    lea     1(%r8), %rax
    imulq   %rax, %r15
    salq    $3, %r15
    addq    %r9, %r15      # r15 = &A[k][k]

    # off2 = r12 * r13 + 8 * r11
    movq    %r13, %rax
    mulq    %r12           # rax = r13 * r12
    movq    %r11, %rcx
    salq    $3, %rcx
    addq    %rcx, %rax
    addq    %r9, %rax      # rax = &A[r13][k]

    # Now swap r14 doubles from r15 and rax
    # r14 = count
    cmpq    $0, %r14
    jle     .Lno_swap

    # We can use SSE to swap 2 doubles at a time
    # But let's keep it simple with scalar moves, or use SSE2.
    # Let's use SSE2 to move 2 doubles (16 bytes) at a time when possible.
    # For simplicity, let's just do scalar.

.Lswap_loop:
    movsd   (%r15), %xmm0
    movsd   (%rax), %xmm1
    movsd   %xmm0, (%rax)
    movsd   %xmm1, (%r15)
    addq    $8, %r15
    addq    $8, %rax
    decq    %r14
    jg      .Lswap_loop

.Lno_swap:
    # Now perform elimination: for i = k+1 to n-1
    #   A[i][k] /= A[k][k]
    #   for j = k+1 to n-1:
    #     A[i][j] -= A[i][k] * A[k][j]

    # Get pivot value: A[k][k] after swap
    # A[k][k] is at r9 + 8*(r11*n + r11) = r15_original
    # We need to reload it. Let me recompute.
    movq    %r11, %r15
    lea     1(%r8), %rax
    imulq   %rax, %r15
    salq    $3, %r15
    addq    %r9, %r15      # r15 = &A[k][k]
    movsd   (%r15), %xmm2  # xmm2 = A[k][k] = pivot

    # i loop: from k+1 to n-1
    lea     1(%r11), %r13
    cmpq    %r8, %r13
    jge     .Lnext_k       # No rows below

.Linner_i:
    # r13 = i
    # A[i][k] is at r9 + 8*(i*n + k) = r9 + r12*r13 + 8*r11
    movq    %r13, %rax
    mulq    %r12           # rax = i * 8*n
    movq    %r11, %rcx
    salq    $3, %rcx
    addq    %rcx, %rax
    addq    %r9, %rax      # rax = &A[i][k]

    # A[i][k] /= pivot
    divsd   %xmm2, (%rax)  # A[i][k] = A[i][k] / pivot
    movsd   (%rax), %xmm3  # xmm3 = A[i][k] (the multiplier)

    # Now for j = k+1 to n-1:
    #   A[i][j] -= A[i][k] * A[k][j]
    # A[i][j] is at rax + 8*(j - k)
    # A[k][j] is at r15 + 8*(j - k)

    # j starts at k+1
    lea     1(%r11), %r14
    cmpq    %r8, %r14
    jge     .Lnext_i       # No columns

    # r14 = j, starts at k+1
    # offset = 8 * (j - k) = 8 * (r14 - r11)
    # But we can just use pointers that advance.
    # ptr_Aij = rax + 8
    # ptr_Akj = r15 + 8

    addq    $8, %rax       # rax now points to A[i][k+1]
    addq    $8, %r15       # r15 now points to A[k][k+1]

.Linner_j:
    # A[i][j] -= A[i][k] * A[k][j]
    # xmm3 = A[i][k]
    # Load A[k][j] into xmm1
    movsd   (%r15), %xmm1
    mulsd   %xmm3, %xmm1   # xmm1 = A[i][k] * A[k][j]
    # A[i][j] -= xmm1
    movsd   (%rax), %xmm4
    subsd   %xmm1, %xmm4
    movsd   %xmm4, (%rax)

    addq    $8, %rax
    addq    $8, %r15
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
