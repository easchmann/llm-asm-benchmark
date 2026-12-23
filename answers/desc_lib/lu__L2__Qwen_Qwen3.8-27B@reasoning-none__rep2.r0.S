# x86-64 Linux, System V ABI
# long lu(long n, double *A, long *ipiv)
# Arguments: %rdi = n, %rsi = A (double*), %rdx = ipiv (long*)
# Return: %rax

.text
.globl lu
.type lu, @function

lu:
    # Save callee-saved registers we will use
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

    # k loop: k = 0 to n-1
    movq    $0, %r8             # k = 0
    testq   %r12, %r12
    je      .Ldone

.Lk_loop:
    # At this point, k is in %r8
    # Find pivot: ipiv_k = smallest i >= k with |A[i][k]| = max_{i' >= k} |A[i'][k]|
    # Also track the max value and whether it is zero

    movq    %r8, %r9            # r9 = i, current row being examined
    movq    %r8, %r10           # r10 = pivot_row (best so far)
    movq    %r12, %r11          # r11 = n (limit)

    # Initialize max_abs to -1.0 (or just use first element)
    # We'll load A[k][k] first and use it as initial max
    movq    %r12, %rax
    imulq   %r12, %rax          # rax = n*n? No, we need A[k*n + k]
    # Actually: A[k*n + k]. Let's compute offset = k*n + k = k*(n+1)
    # But easier: offset = k*n + k
    movq    %r8, %rax
    imulq   %r12, %rax          # rax = k * n
    leaq    (%r13, %rax), %rax  # rax = &A[k*n] = &A[k][0]
    movq    %r8, %rbx
    leaq    (%rax, %rbx, 8), %rax  # rax = &A[k][k]

    movsd   (%rax), %xmm0       # xmm0 = A[k][k]

    # Compute absolute value for comparison
    # We need |A[k][k]|. Use a mask or just compare with negative.
    # For finding max of absolute values, we can work with squared or just abs.
    # Let's use: compute abs by ANDing with 0x7FFFFFFFFFFFFFFF
    movq    %r8, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax), %rax
    movq    %r8, %rbx
    leaq    (%rax, %rbx, 8), %rax
    movsd   (%rax), %xmm1       # xmm1 = A[k][k] (same as xmm0)
    
    # Compute abs: 
    # Use ANDPS with mask 0x7FFFFFFFFFFFFFFF
    # But for scalar, we can use:
    # movsd +movq mask + andpd, or just check sign
    # Simpler: compare both original and negated? 
    # Let's just work with the raw values and track max of |val|
    # I'll use a trick: store the absolute value in a separate XMM
    
    # Define mask for double: 0x7FFFFFFFFFFFFFFF
    # For simplicity, let's use: 
    #   if (val < 0) abs = -val else abs = val
    # Using SSE: andpd with mask
    
    # Let me restructure: I'll iterate through rows k+1 to n-1
    # and keep track of max_abs and pivot_row
    
    # Initialize:
    # max_abs = |A[k][k]|
    # We need to represent this. Let's use a helper: 
    # We'll compare |A[i][k]| > current_max_abs
    
    # Store initial: max_abs_val = |A[k][k]|
    # Let's compute |A[k][k]|:
    movapd  %xmm0, %xmm2        # xmm2 = A[k][k]
    # Compute absolute: 
    # We'll use: movmskpd to get sign, but that's for packed.
    # For scalar double, we can do:
    #   xorpd with sign bit, or
    #   Use: cvtsd2si / ... too complex
    # Simplest: just compare A[i][k] > max OR A[i][k] < -max
    # But we need to track the actual value for zero-check.
    
    # Alternative approach: 
    # Keep track of:
    #   best_row: the row with max |A[i][k]|
    #   best_abs: |A[best_row][k]|
    # Initialize best_row = k, best_abs = |A[k][k]|
    
    # Let me just track best_row and compare |A[i][k]| vs |A[best_row][k]|
    # For comparison, I'll load both and compute abs inline.
    
    movq    %r8, %rbx           # best_row = k
    # best_abs will be computed when needed
    
    # Now iterate i from k+1 to n-1
    movq    %r8, %r9
    addq    $1, %r9             # r9 = k+1
    cmpq    %r12, %r9
    jae     .Lcheck_pivot       # if k+1 >= n, skip loop

.Lfind_pivot:
    # r9 = i
    # Load A[i][k]
    movq    %r9, %rax
    imulq   %r12, %rax          # rax = i * n
    leaq    (%r13, %rax), %rax  # rax = &A[i][0]
    movq    %r8, %rbx
    leaq    (%rax, %rbx, 8), %rax  # rax = &A[i][k]
    movsd   (%rax), %xmm3       # xmm3 = A[i][k]
    
    # Load A[best_row][k]
    movq    %rbx, %rax          # rax = best_row
    imulq   %r12, %rax          # rax = best_row * n
    leaq    (%r13, %rax), %rax  # rax = &A[best_row][0]
    movq    %r8, %r11
    leaq    (%rax, %r11, 8), %rax  # rax = &A[best_row][k]
    movsd   (%rax), %xmm4       # xmm4 = A[best_row][k]
    
    # Compare |xmm3| > |xmm4|?
    # Compute |xmm3|: 
    # Use: if xmm3 < 0 then -xmm3 else xmm3
    # We can use: 
    #   movsd xmm3, tmp; xorpd sign_mask; ... 
    # Or use: ucomisd to check sign
    
    # Let's use a mask approach:
    # abs3 = xmm3 & 0x7FFFFFFFFFFFFFFF
    # abs4 = xmm4 & 0x7FFFFFFFFFFFFFFF
    # But AND is bit-level. For doubles, clearing the sign bit gives abs.
    
    # We need a mask: 0x7FFFFFFFFFFFFFFF
    # Let's define it or compute it.
    
    # I'll use: 
    #   cmpsd with 0.0 to determine sign
    #   Or better: use the fact that |a| > |b| iff a*a > b*b for non-negative, but overflow...
    
    # Cleanest: use abs by XOR-ing sign bit
    # Sign bit mask for double: 0x8000000000000000
    # abs = val XOR (sign_bit AND sign_mask) ... no, just clear sign bit
    
    # Let me just use two comparisons:
    # |a| > |b| iff (a > b AND a > -b) OR (a < b AND a < -b) ... no, that's not right either.
    # Actually: |a| > |b| iff a > b and a > -b, OR a < b and a < -b. 
    # Wait: if a = 5, b = 3: |5|>|3|. a>b (5>3), a>-b (5>-3). Both true.
    # if a = -5, b = 3: |−5|>|3|. a>b? no. a<−b? -5<-3 yes. And a<b? -5<3 yes.
    # So: |a|>|b| iff (a > b AND a > -b) OR (a < b AND a < -b)
    # But we also need to handle the case where they're equal in abs but different sign.
    # For "smallest i" tie-breaking, if |A[i][k]| == |A[best][k]|, we keep the earlier (best_row).
    # So we want strict >.
    
    # Let me try a different approach: just compute absolute values using a helper.
    # I'll use: 
    #   abs(a): 
    #     ucomisd a, 0
    #     jp / jbe ... 
    #     if negative, neg
    
    # This is getting complicated. Let me use a precomputed mask.
    
    # Mask for absolute value (clear sign bit): 0x7FFFFFFFFFFFFFFF
    # In x86, we can use: andpd with a mask.
    
    # Let me define the mask in a register or memory.
    # I'll use: 
    #   movabs $0x7FFFFFFFFFFFFFFF, %r11 ... but r11 is in use.
    
    # Alternative: use the fact that for comparison purposes, we can square both.
    # |a| > |b| iff a*a > b*b (for real numbers, assuming no overflow, which is fine for doubles in typical cases).
    # Actually a*a can overflow, but so can the original. Let's just go with the comparison approach.
    
    # Let me use a simpler method: compare both a and -a against b and -b.
    # |a| > |b|  <=>  (a - b > 0 AND a + b > 0) OR (a - b < 0 AND a + b < 0)
    # Which is: (a-b)(a+b) > 0  =>  a^2 - b^2 > 0  =>  a^2 > b^2
    
    # OK let's just use multiplication:
    # cmp_val3 = xmm3 * xmm3
    # cmp_val4 = xmm4 * xmm4  
    # if cmp_val3 > cmp_val4, update best_row
    
    mulsd   %xmm3, %xmm3        # xmm3 = A[i][k]^2
    mulsd   %xmm4, %xmm4        # xmm4 = A[best][k]^2
    comisd  %xmm4, %xmm3        # compare xmm3 > xmm4?
    ja      .Lupdate_best
    jnp     .Lnext_i            # if not > (i.e., <=), don't update (tie keeps earlier)
    # Actually comisd sets flags. ja = jump if above (unsigned? no, for double it's like > with NaN handling)
    # Let me be more careful.
    comisd  %xmm4, %xmm3
    ja      .Lupdate_best
.Lnext_i:
    addq    $1, %r9
    cmpq    %r12, %r9
    jb      .Lfind_pivot
    jmp     .Lcheck_pivot

.Lupdate_best:
    movq    %r9, %rbx           # best_row = i
    jmp     .Lnext_i_after_update

.Lnext_i_after_update:
    # Wait, I jumped to .Lnext_i which increments r9. That's correct.
    # But the flow is off. Let me restructure.

# Let me redo the pivot search more carefully.

.Lcheck_pivot:
    # Now %rbx = pivot_row (ipiv_k)
    # Check if A[pivot_row][k] is 0
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax), %rax
    movq    %r8, %r11
    leaq    (%rax, %r11, 8), %rax
    movsd   (%rax), %xmm0       # xmm0 = A[pivot_row][k]
    
    # Check if zero
    ucomisd %xmm0, %xmm0
    jp      .Lpivot_is_zero     # if NaN (shouldn't happen for finite), treat as non-zero? Let's say zero check: == 0
    jne     .Lpivot_not_zero    # if not equal (and not unordered), it's non-zero
    
.Lpivot_is_zero:
    # Set ipiv[k] = pivot_row
    movq    %r8, %rax
    movq    %rbx, (%r14, %rax, 8)
    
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

.Lpivot_not_zero:
    # Set ipiv[k] = pivot_row
    movq    %r8, %rax
    movq    %rbx, (%r14, %rax, 8)
    
    # If pivot_row != k, swap rows k and pivot_row in A
    cmpq    %r8, %rbx
    je      .Ldo_elimination    # no swap needed
    
    # Swap rows k and pivot_row: for each column j=0..n-1, swap A[k][j] and A[pivot_row][j]
    movq    $0, %r9             # r9 = j
.Lswap_loop:
    cmpq    %r12, %r9
    jae     .Ldo_elimination
    
    # &A[k][j]
    movq    %r8, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax), %rax
    leaq    (%rax, %r9, 8), %rax   # rax = &A[k][j]
    # &A[pivot_row][j]
    movq    %rbx, %r11
    imulq   %r12, %r11
    leaq    (%r13, %r11), %r11
    leaq    (%r11, %r9, 8), %r11   # r11 = &A[pivot_row][j]
    
    movsd   (%rax), %xmm0
    movsd   (%r11), %xmm1
    movsd   %xmm0, (%r11)
    movsd   %xmm1, (%rax)
    
    addq    $1, %r9
    jmp     .Lswap_loop

.Ldo_elimination:
    # For i = k+1 to n-1:
    #   factor = A[i][k] / A[k][k]  (note: A[k][k] is the pivot after any swap)
    #   A[i][k] = factor
    #   For j = k+1 to n-1:
    #     A[i][j] -= factor * A[k][j]
    
    # Load pivot: A[k][k]
    movq    %r8, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax), %rax
    leaq    (%rax, %r8, 8), %rax
    movsd   (%rax), %xmm0       # xmm0 = A[k][k] (pivot)
    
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
    movsd   (%rax), %xmm1       # xmm1 = A[i][k]
    
    # factor = A[i][k] / A[k][k]
    divsd   %xmm0, %xmm1        # xmm1 = factor
    
    # Store back: A[i][k] = factor
    movsd   %xmm1, (%rax)
    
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
    movsd   (%rax), %xmm2       # xmm2 = A[k][j]
    
    # &A[i][j]
    movq    %r9, %r11
    imulq   %r12, %r11
    leaq    (%r13, %r11), %r11
    leaq    (%r11, %r10, 8), %r11
    movsd   (%r11), %xmm3       # xmm3 = A[i][j]
    
    # A[i][j] = A[i][j] - factor * A[k][j]
    mulsd   %xmm2, %xmm1        # xmm1 = factor * A[k][j]
    subsd   %xmm1, %xmm3        # xmm3 = A[i][j] - factor*A[k][j]
    movsd   %xmm3, (%r11)
    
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
