    .text
    .globl lu
    .type lu, @function

lu:
    # System V: rdi = n, rsi = A, rdx = ipiv
    # Return in rax (info)

    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %rcx
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    # Set up variables
    # n in r12
    # A in r13
    # ipiv in r14
    # info in r15 (0 initially)

    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # A
    movq    %rdx, %r14      # ipiv
    movq    $0, %r15        # info

    # k loop: k from 0 to n-1
    # r11 = k (column index)
    movq    $0, %r11        # k = 0

    .Lk_loop:
    # k is in r11
    # if k >= n, break
    cmpq    %r12, %r11
    jge     .Ldone

    # Find p: smallest row i >= k with max |A[i][k]|
    # We need to iterate i from k to n-1, find max |A[i][k]|
    # Start with i = k
    # max_val = |A[k][k]|, p = k
    # Then for i = k+1 to n-1: if |A[i][k]| > max_val, update

    # Load A[k][k] = A[k*n + k]
    # address = A + k*n + k
    movq    %r11, %rax
    imulq   %r12, %rax      # rax = k * n
    addq    %r11, %rax      # rax = k*n + k
    addq    %r13, %rax      # rax = address of A[k][k]
    movsd   (%rax), %xmm0   # xmm0 = A[k][k]

    # Compute |A[k][k]|
    # Use andps to mask sign bit (bit 31 of the low 32-bit float... wait, it's double)
    # For double, sign bit is bit 63. We can XOR with 0x8000000000000000 or AND with mask.
    # Actually, we can just use andpd with mask 0x7FFFFFFFFFFFFFFF
    movaps  (%_abs_mask), %xmm1  # load mask
    andpd   %xmm0, %xmm1         # xmm1 = |A[k][k]|

    # p = k
    movq    %r11, %r8       # r8 = p = k
    # max is in xmm1

    # Loop i from k+1 to n-1
    # r9 = i
    leaq    1(%r11), %r9    # r9 = k+1

    .Lfind_p:
    cmpq    %r12, %r9
    jge     .Lfound_p

    # Load A[i][k] = A[i*n + k]
    movq    %r9, %rax
    imulq   %r12, %rax      # rax = i * n
    addq    %r11, %rax      # rax = i*n + k
    addq    %r13, %rax      # rax = address of A[i][k]
    movsd   (%rax), %xmm2   # xmm2 = A[i][k]

    # Compute |A[i][k]|
    andpd   %xmm2, %xmm1    # wait, we need to compute |A[i][k]| and compare with current max
    # Let me redo: we need abs of A[i][k]
    movaps  (%_abs_mask), %xmm3
    andpd   %xmm2, %xmm3    # xmm3 = |A[i][k]|

    # Compare: if xmm3 > xmm1, then update
    # For doubles, we can use ucomisd. But ucomisd sets flags for comparison.
    # However, we want to handle NaN? The problem doesn't mention NaN, so let's assume no NaN.
    # ucomisd xmm3, xmm1: sets flags based on xmm3 - xmm1
    # If xmm3 > xmm1, then CF=0, ZF=0
    # If xmm3 == xmm1, then ZF=1
    # If xmm3 < xmm1, then CF=1
    # If unordered (NaN), ZF=CF=PF=1
    ucomisd %xmm1, %xmm3
    ja      .Lupdate_p      # if |A[i][k]| > max, jump to update

    # Otherwise, keep current max
    # Increment i
    addq    $1, %r9
    jmp     .Lfind_p

    .Lupdate_p:
    movq    %r9, %r8        # p = i
    movaps  %xmm3, %xmm1    # max = |A[i][k]|
    addq    $1, %r9
    jmp     .Lfind_p

    .Lfound_p:
    # p is in r8, max is in xmm1 (not really needed further)
    # Store ipiv[k] = p
    movq    %r8, %rax
    imulq   $8, %rax        # rax = p * 8 (ipiv is long*, 8 bytes each)
    # Wait, ipiv[k] = p, so we store at ipiv + k*8
    movq    %r11, %rax
    imulq   $8, %rax        # rax = k * 8
    addq    %r14, %rax      # rax = address of ipiv[k]
    movq    %r8, (%rax)     # ipiv[k] = p

    # Now, swap rows k and p of A if p != k
    # Actually, we should always swap if p != k, but the code says "if A[p][k] != 0: swap rows k and p"
    # Wait, re-reading: the swap happens inside the "if A[p][k] != 0" block.
    # So if A[p][k] == 0, we don't swap, and we set info.

    # Check if A[p][k] != 0
    # Load A[p][k]
    movq    %r8, %rax
    imulq   %r12, %rax      # rax = p * n
    addq    %r11, %rax      # rax = p*n + k
    addq    %r13, %rax      # rax = address of A[p][k]
    movsd   (%rax), %xmm0   # xmm0 = A[p][k]

    # Check if xmm0 is zero (both sign bits? No, just the value)
    # A double is zero if all bits are 0 (or -0.0 which is also effectively zero for our purpose)
    # Actually, -0.0 has bit 63 set but rest 0. For the check "!= 0", both 0.0 and -0.0 should be treated as zero? 
    # In floating point, 0.0 == -0.0 is true. So we should treat -0.0 as zero too.
    # Let's check if the value is exactly zero: use ucomisd with zero.
    # Or simpler: andpd with mask, then check if result is 0.
    # Actually, just compare with 0.0 using ucomisd.
    movsd   (%_zero), %xmm1
    ucomisd %xmm1, %xmm0
    # If xmm0 == 0.0 (or -0.0), ZF=1
    # If xmm0 != 0.0, then either CF or !CF depending on sign
    # Let's just check: if ZF=1, then it's zero (or unordered, but no NaNs)
    jz      .Lp_is_zero

    # A[p][k] != 0
    # Swap rows k and p if p != k
    cmpq    %r8, %r11
    je      .Lskip_swap

    # Swap: for each column j from 0 to n-1:
    #   temp = A[k][j]; A[k][j] = A[p][j]; A[p][j] = temp
    # r10 = j
    movq    $0, %r10

    .Lswap_row:
    cmpq    %r12, %r10
    jge     .Lskip_swap

    # A[k][j] is at A + k*n + j
    movq    %r11, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    addq    %r13, %rax
    movsd   (%rax), %xmm2   # xmm2 = A[k][j]

    # A[p][j] is at A + p*n + j
    movq    %r8, %rcx
    imulq   %r12, %rcx
    addq    %r10, %rcx
    addq    %r13, %rcx
    movsd   (%rcx), %xmm3   # xmm3 = A[p][j]

    # Store A[k][j] = A[p][j], A[p][j] = temp
    movsd   %xmm3, (%rax)   # A[k][j] = xmm3
    movsd   %xmm2, (%rcx)   # A[p][j] = xmm2

    addq    $1, %r10
    jmp     .Lswap_row

    .Lskip_swap:
    # Now, for each row i from k+1 to n-1:
    #   A[i][k] = A[i][k] / A[k][k]
    # We need A[k][k] which is now at A[k*n + k] (after swap, it's the pivot)
    # Let's reload it or keep it. Actually, if we swapped, A[k][k] is now what was A[p][k].
    # But we already have it in xmm0 from before the swap? No, we loaded it before.
    # Actually, after swap, A[k][k] changed. Let's reload.
    # But wait, if p == k, we didn't swap, so A[k][k] is still the original.
    # Let's just reload A[k][k] to be safe.
    movq    %r11, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    addq    %r13, %rax
    movsd   (%rax), %xmm0   # xmm0 = A[k][k] (the pivot)

    # Loop i from k+1 to n-1
    leaq    1(%r11), %r9    # r9 = i

    .Leliminate_col:
    cmpq    %r12, %r9
    jge     .Leliminate_rows

    # A[i][k] = A[i][k] / A[k][k]
    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    addq    %r13, %rax
    movsd   (%rax), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)

    addq    $1, %r9
    jmp     .Leliminate_col

    .Leliminate_rows:
    # Now, for each row i from k+1 to n-1:
    #   for each column j from k+1 to n-1:
    #       A[i][j] = A[i][j] - A[i][k] * A[k][j]
    # We need A[i][k] (which we just computed) and A[k][j]

    # We can preload A[k][j] for all j from k+1 to n-1? Or load on the fly.
    # Let's do nested loops.

    leaq    1(%r11), %r9    # r9 = i (outer loop)

    .Louter_i:
    cmpq    %r12, %r9
    jge     .Lnext_k

    # For this i, we have A[i][k] already stored. Let's load it.
    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    addq    %r13, %rax
    movsd   (%rax), %xmm0   # xmm0 = A[i][k]

    # Inner loop: j from k+1 to n-1
    leaq    1(%r11), %r10   # r10 = j

    .Linner_j:
    cmpq    %r12, %r10
    jge     .Lnext_i

    # A[k][j]
    movq    %r11, %rcx
    imulq   %r12, %rcx
    addq    %r10, %rcx
    addq    %r13, %rcx
    movsd   (%rcx), %xmm1   # xmm1 = A[k][j]

    # A[i][j]
    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    addq    %r13, %rax
    movsd   (%rax), %xmm2   # xmm2 = A[i][j]

    # A[i][j] = A[i][j] - A[i][k] * A[k][j]
    mulsd   %xmm1, %xmm0    # xmm0 = A[i][k] * A[k][j]
    subsd   %xmm0, %xmm2    # xmm2 = A[i][j] - product
    movsd   %xmm2, (%rax)   # store

    addq    $1, %r10
    jmp     .Linner_j

    .Lnext_i:
    addq    $1, %r9
    jmp     .Louter_i

    .Lnext_k:
    addq    $1, %r11
    jmp     .Lk_loop

    .Lp_is_zero:
    # A[p][k] == 0
    # if info == 0, set info = k + 1
    cmpq    $0, %r15
    jne     .Lnext_k2
    leaq    1(%r11), %r15   # info = k + 1

    .Lnext_k2:
    addq    $1, %r11
    jmp     .Lk_loop

    .Ldone:
    # Return info in rax
    movq    %r15, %rax

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %rcx
    popq    %rbx
    popq    %rbp
    ret

    .align 4
    .globl _abs_mask
_abs_mask:
    .quad   0x7FFFFFFFFFFFFFFF

    .globl _zero
_zero:
    .double 0.0

    .size lu, .-lu
