    .text
    .globl lu
    .type lu, @function

    .align 16
.Lmask_abs:
    .double 0x7FFFFFFF00000000   # mask to clear sign bit of double
    .double 0x7FFFFFFF00000000
.Lone:
    .double 1.0
    .double 0.0

lu:
    # System V: rdi = n, rsi = A, rdx = ipiv
    # Save n
    movq  %rdi, %r10            # r10 = n
    movq  %rsi, %r11            # r11 = A
    movq  %rdx, %r12            # r12 = ipiv

    xorl  %eax, %eax            # default return 0
    testq %r10, %r10
    jle   .Ldone

    # We'll use r9 for k (loop variable)
    # r8 = n (redundant with r10 but keeps things clear)
    movq  %r10, %r8

.Louter:
    # r9 = k
    # Find pivot: row p in [k, n-1] with max |A[p][k]|
    # A[i][k] address = r11 + (i * n + k) * 8

    # Initialize
    movq  %r9, %r14             # r14 = best_row = k
    movq  %r9, %r15             # r15 = i = k

    # best_abs = 0.0
    xorpd %xmm0, %xmm0

    # Load mask into xmm3 once
    movapd .Lmask_abs(%rip), %xmm3

.Lfind_pivot:
    # Address of A[i][k]
    movq  %r15, %rax
    mulq  %r10, %rax            # rax = i * n
    addq  %r9, %rax             # rax = i*n + k
    shlq  $3, %rax              # rax = (i*n+k)*8
    leaq  (%r11, %rax, 1), %rax # rax = &A[i][k]

    movsd (%rax), %xmm1         # xmm1 = A[i][k]

    # abs: clear sign bit
    andpd %xmm3, %xmm1, %xmm1   # xmm1 = |A[i][k]|

    # Compare with best_abs (xmm0): update only if strictly greater
    ucomisd %xmm0, %xmm1
    jp    .Lpivot_no_update     # NaN: don't update
    jae   .Lpivot_no_update     # xmm1 <= xmm0: don't update

    # xmm1 > xmm0
    movapd %xmm1, %xmm0         # xmm0 = xmm1
    movq  %r15, %r14            # r14 = i

.Lpivot_no_update:
    incq  %r15
    cmpq  %r10, %r15
    jl    .Lfind_pivot

    # After loop: xmm0 = max |A[p][k]|, r14 = p
    # Check if max is zero
    xorpd %xmm1, %xmm1          # xmm1 = 0.0
    ucomisd %xmm1, %xmm0
    jp    .Lskip_col            # NaN: treat as non-zero (shouldn't happen for real inputs, but safe)
    jne   .Lskip_col            # xmm0 != 0: proceed

    # Max is zero: skip this column (no swap, no elimination)
    # Return value should be k+1 if this is the first such column
    # Since we process in order, we can just return k+1 immediately
    leaq  (%r9, $1), %rax
    jmp   .Ldone_ret

.Lskip_col:
    # Store ipiv[k] = p
    movq  %r9, %rax
    shlq  $3, %rax
    leaq  (%r12, %rax, 1), %rax
    movq  %r14, (%rax)

    # Swap rows k and p if k != p
    cmpq  %r9, %r14
    je    .Leliminate

    # Compute row bases
    # Row k base = A + k*n*8
    movq  %r9, %rax
    mulq  %r8, %rax
    leaq  (%r11, %rax, 1), %rax # rax = &A[k][0]

    # Row p base = A + p*n*8
    movq  %r14, %rbx
    mulq  %r8, %rbx
    leaq  (%r11, %rbx, 1), %rbx # rbx = &A[p][0]

    # Swap n doubles
    movq  %r10, %rcx            # rcx = n
    movq  %rax, %r15            # r15 = row_k_ptr
    movq  %rbx, %r16            # r16 = row_p_ptr

.Lswap_loop:
    testq %rcx, %rcx
    je    .Leliminate
    # Swap two doubles at a time (16 bytes)
    # But handle odd n: do one double at the end if needed
    # For simplicity and correctness, let's do 2 at a time, then 1 if odd
    # Actually, let's just do n doubles one by one for simplicity
    movsd (%r15), %xmm1
    movsd (%r16), %xmm2
    movsd %xmm2, (%r15)
    movsd %xmm1, (%r16)
    addq  $8, %r15
    addq  $8, %r16
    decq  %rcx
    jne   .Lswap_loop

.Leliminate:
    # Check if A[k][k] is zero (it should be, since pivot was the max and we only skip if max==0)
    # Actually, if max != 0, then A[k][k] (after swap) = A[p][k] which has |A[p][k]| = max != 0
    # So diagonal is non-zero. Proceed with elimination.

    # Load A[k][k]
    movq  %r9, %rax
    mulq  %r10, %rax
    addq  %r9, %rax
    shlq  $3, %rax
    leaq  (%r11, %rax, 1), %rax
    movsd (%rax), %xmm4         # xmm4 = A[k][k] = pivot

    # Row k base for columns k+1 to n-1
    movq  %r9, %rax
    mulq  %r8, %rax
    leaq  (%r11, %rax, 1), %rax # &A[k][0]
    # Add (k+1)*8 to get &A[k][k+1]
    leaq  (%r9, $1), %rbx
    shlq  $3, %rbx
    addq  %rbx, %rax            # rax = &A[k][k+1]

    # Loop over i = k+1 to n-1
    movq  %r9, %r15
    incq  %r15                  # r15 = i = k+1
    movq  %r10, %r16            # r16 = n

.Lelim_row:
    cmpq  %r16, %r15
    jge   .Lnext_col

    # Row i base
    movq  %r15, %rbx
    mulq  %r8, %rbx
    leaq  (%r11, %rbx, 1), %rbx # &A[i][0]

    # Load A[i][k], divide by pivot, store back
    movq  %r9, %rcx
    shlq  $3, %rcx
    leaq  (%rbx, %rcx, 1), %rcx # &A[i][k]
    movsd (%rcx), %xmm5
    divsd %xmm4, %xmm5          # xmm5 = A[i][k] / A[k][k]
    movsd %xmm5, (%rcx)         # Store L[i][k]

    # Update row i for columns j = k+1 to n-1
    # A[i][j] -= L[i][k] * A[k][j]

    # &A[i][k+1]
    leaq  (%r9, $1), %rdx
    shlq  $3, %rdx
    leaq  (%rbx, %rdx, 1), %rdx # rdx = &A[i][k+1]

    # Number of columns: n - k - 1
    movq  %r10, %rcx
    subq  %r9, %rcx
    decq  %rcx

    testq %rcx, %rcx
    je    .Lnext_row

    # rax = &A[k][k+1]
    # We need to save rax since it gets incremented in the inner loop
    # Let's use r17 for the pivot row pointer
    movq  %rax, %r17

.Lelim_col:
    movsd (%r17), %xmm6         # A[k][j]
    mulsd %xmm5, %xmm6          # L[i][k] * A[k][j]
    movsd (%rdx), %xmm7         # A[i][j]
    subsd %xmm6, %xmm7          # A[i][j] - L[i][k]*A[k][j]
    movsd %xmm7, (%rdx)         # Store back
    addq  $8, %r17
    addq  $8, %rdx
    decq  %rcx
    jne   .Lelim_col

.Lnext_row:
    incq  %r15
    cmpq  %r16, %r15
    jl    .Lelim_row

.Lnext_col:
    incq  %r9
    cmpq  %r10, %r9
    jl    .Louter

    # No zero pivot found, return 0
    xorl  %eax, %eax
.Ldone:
    ret

.Ldone_ret:
    # rax already has k+1
    ret

    .size lu, .-lu
