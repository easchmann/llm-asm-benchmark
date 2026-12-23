# x86-64 Linux, System V ABI
# long lu(long n, double *A, long *ipiv)
# Arguments: %rdi = n, %rsi = A (double*), %rdx = ipiv (long*)
# Return: %rax

.text
.globl lu
.type lu, @function

# Mask for absolute value (clear sign bit of double): 0x7FFFFFFFFFFFFFFF
.align 4
.Lmask_abs:
    .quad 0x7FFFFFFFFFFFFFFF

lu:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = A
    movq    %rdx, %r14          # r14 = ipiv

    # Load absolute value mask
    movq    .Lmask_abs, %r11    # r11 = 0x7FFFFFFFFFFFFFFF

    # k loop: k = 0 to n-1
    movq    $0, %r8             # k = 0
    testq   %r12, %r12
    je      .Ldone

.Lk_loop:
    # Find pivot: ipiv_k = smallest i >= k with |A[i][k]| = max_{i' >= k} |A[i'][k]|
    movq    %r8, %r10           # r10 = pivot_row = k (initial best)
    movq    %r8, %r9            # r9 = i = k (current row)

    # Initialize: we'll compare |A[i][k]| with |A[pivot_row][k]|
    # We need the absolute value of the pivot element to check for zero later
    # First, compute |A[k][k]| and store it, also check if it's the max

    # We'll iterate i from k to n-1, tracking the best row
    # Start with i = k, best = k
    # For each i > k, if |A[i][k]| > |A[best][k]|, update best

    movq    %r12, %r15          # r15 = n (loop bound)

    # Process first element i = k as the initial best
    # Load A[k][k], compute abs
    movq    %r8, %rax
    imulq   %r12, %rax          # rax = k * n
    leaq    (%r13, %rax), %rax  # rax = &A[k][0]
    leaq    (%rax, %r8, 8), %rax  # rax = &A[k][k]
    movsd   (%rax), %xmm0       # xmm0 = A[k][k]
    # Compute abs: and with mask
    movq    .Lmask_abs, %rax
    andpd   (%rax), %xmm0       # This doesn't work for scalar. Use different approach.
    # For scalar double, we can do:
    # movmskpd, but simpler: just keep the value and compare absolute values
    # Actually, let's use a helper function in registers

    # Better approach: store the absolute value in a register
    # abs(x): if sign bit set, flip sign. For comparison, we can square.
    # But let's just use: load the value, and for comparison, compute abs using AND.
    # For scalar: 
    #   movsd mem, %xmm0
    #   then to get abs: we can use: 
    #   movq %xmm0, %rax; and $0x7FFFFFFFFFFFFFFF, %rax; movq %rax, %xmm1
    # But that's slow. Let's use the fact that for comparison of absolute values:
    # |a| > |b| iff (a*a > b*b) for non-NaN.
    # Or: use ucomisd with 0.0 to check sign, but that's branchy.
    # 
    # Let's use: store the squared value for comparison.
    # We'll keep best_sq = |A[best][k]|^2, and compare A[i][k]^2 with best_sq.

    # Load A[k][k], square it
    movsd   (%rax), %xmm0       # xmm0 = A[k][k]
    mulsd   %xmm0, %xmm0        # xmm0 = A[k][k]^2 = |A[k][k]|^2
    movapd  %xmm0, %xmm1        # xmm1 = best_sq (initially A[k][k]^2)

    # Now iterate i from k+1 to n-1
    addq    $1, %r9             # r9 = k+1
    cmpq    %r12, %r9
    jae     .Lpivot_found

.Lfind_pivot_loop:
    # Load A[i][k]
    movq    %r9, %rax
    imulq   %r12, %rax          # rax = i * n
    leaq    (%r13, %rax), %rax  # rax = &A[i][0]
    movq    %r8, %rbx           # save k in rbx temporarily? No, r8 is k
    leaq    (%rax, %r8, 8), %rax  # rax = &A[i][k]
    movsd   (%rax), %xmm2       # xmm2 = A[i][k]
    mulsd   %xmm2, %xmm2        # xmm2 = A[i][k]^2

    # Compare xmm2 > xmm1 (best_sq)?
    comisd  %xmm1, %xmm2
    ja      .Lupdate_best
    jnp     .Lnext_i            # if not above (i.e., <= or NaN), don't update

.Lupdate_best:
    movq    %r9, %r10           # r10 = pivot_row = i
    movapd  %xmm2, %xmm1        # xmm1 = best_sq = A[i][k]^2
    jmp     .Lnext_i

.Lnext_i:
    addq    $1, %r9
    cmpq    %r12, %r9
    jb      .Lfind_pivot_loop

.Lpivot_found:
    # r10 = pivot_row
    # Check if A[pivot_row][k] is zero
    movq    %r10, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax), %rax
    leaq    (%rax, %r8, 8), %rax
    movsd   (%rax), %xmm3       # xmm3 = A[pivot_row][k]

    # Check if zero: compare with 0.0
    # We can check: is |A[pivot_row][k]| == 0? 
    # xmm3 == 0.0?
    # Use ucomisd with 0.0
    # Or: just check if xmm3 is 0 by comparing to zero
    # Let's do: ucomisd %xmm3, %xmm3 to detect NaN (shouldn't happen), 
    # then check if it's actually zero.
    # Simpler: multiply by itself and check if zero, but we already have the square in xmm1
    # Actually, xmm1 = A[pivot_row][k]^2. If xmm1 is 0.0, then A[pivot_row][k] is 0.
    # Compare xmm1 with 0.0

    # Load 0.0
    xorpd   %xmm4, %xmm4        # xmm4 = 0.0
    comisd  %xmm4, %xmm1        # compare xmm1 > 0.0?
    ja      .Lpivot_nonzero
    # If xmm1 <= 0.0, it must be 0.0 (since square is non-negative)
    # But check for NaN? Squares of finite doubles are non-negative finite.
    # If input had NaN, this is undefined behavior anyway.
    jp      .Lpivot_is_zero     # if unordered (NaN), treat as zero? Let's say error.
    # If xmm1 == 0.0:
    ucomisd %xmm4, %xmm1
    jp      .Lpivot_is_zero
    je      .Lpivot_is_zero

.Lpivot_nonzero:
    # Set ipiv[k] = pivot_row
    movq    %r8, %rax
    movq    %r10, (%r14, %rax, 8)

    # If pivot_row != k, swap rows k and pivot_row
    cmpq    %r8, %r10
    je      .Ldo_elimination

    # Swap rows k and pivot_row: for each column j=0..n-1
    movq    $0, %r9             # j = 0
.Lswap_loop:
    cmpq    %r12, %r9
    jae     .Ldo_elimination

    # &A[k][j]
    movq    %r8, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax), %rax
    leaq    (%rax, %r9, 8), %rax   # rax = &A[k][j]

    # &A[pivot_row][j]
    movq    %r10, %r11
    imulq   %r12, %r11
    leaq    (%r13, %r11), %r11
    leaq    (%r11, %r9, 8), %r11   # r11 = &A[pivot_row][j]

    movsd   (%rax), %xmm5
    movsd   (%r11), %xmm6
    movsd   %xmm5, (%r11)
    movsd   %xmm6, (%rax)

    addq    $1, %r9
    jmp     .Lswap_loop

.Ldo_elimination:
    # For i = k+1 to n-1:
    #   factor = A[i][k] / A[k][k]
    #   A[i][k] = factor
    #   For j = k+1 to n-1:
    #     A[i][j] -= factor * A[k][j]

    # Load pivot: A[k][k] (after swap if needed)
    movq    %r8, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax), %rax
    leaq    (%rax, %r8, 8), %rax
    movsd   (%rax), %xmm7       # xmm7 = A[k][k] (pivot)

    movq    %r8, %r9
    addq    $1, %r9             # r9 = i = k+1
    cmpq    %r12, %r9
    jae     .Lnext_k

.Leliminate_i:
    # Load A[i][k]
    movq    %r9, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax), %rax
    leaq    (%rax, %r8, 8), %rax
    movsd   (%rax), %xmm5       # xmm5 = A[i][k]

    # factor = A[i][k] / A[k][k]
    divsd   %xmm7, %xmm5        # xmm5 = factor

    # Store back: A[i][k] = factor
    movsd   %xmm5, (%rax)

    # For j = k+1 to n-1: A[i][j] -= factor * A[k][j]
    movq    %r8, %r10
    addq    $1, %r10            # r10 = j = k+1
    cmpq    %r12, %r10
    jae     .Lnext_i

.Leliminate_j:
    # &A[k][j]
    movq    %r8, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax), %rax
    leaq    (%rax, %r10, 8), %rax
    movsd   (%rax), %xmm6       # xmm6 = A[k][j]

    # &A[i][j]
    movq    %r9, %r11
    imulq   %r12, %r11
    leaq    (%r13, %r11), %r11
    leaq    (%r11, %r10, 8), %r11
    movsd   (%r11), %xmm0       # xmm0 = A[i][j]

    # A[i][j] = A[i][j] - factor * A[k][j]
    mulsd   %xmm6, %xmm5        # xmm5 = factor * A[k][j]
    subsd   %xmm5, %xmm0        # xmm0 = A[i][j] - factor*A[k][j]
    movsd   %xmm0, (%r11)

    addq    $1, %r10
    cmpq    %r12, %r10
    jb      .Leliminate_j

.Lnext_i:
    addq    $1, %r9
    cmpq    %r12, %r9
    jb      .Leliminate_i

.Lnext_k:
    addq    $1, %r8
    cmpq    %r12, %r8
    jb      .Lk_loop
    jmp     .Ldone

.Lpivot_is_zero:
    # Set ipiv[k] = pivot_row
    movq    %r8, %rax
    movq    %r10, (%r14, %rax, 8)

    # Return k+1
    movq    %r8, %rax
    addq    $1, %rax

    # Restore registers
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Ldone:
    # Return 0
    xorl    %eax, %eax

    # Restore registers
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size lu, .-lu
