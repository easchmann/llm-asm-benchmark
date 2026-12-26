    .text
    .globl lu
    .type lu, @function

# _abs_mask: mask for absolute value of a double (clear sign bit)
# _zero: 0.0 as double
    .section .rodata
    .align 8
    .globl _lu_abs_mask
_lu_abs_mask:
    .quad   0x7FFFFFFFFFFFFFFF

    .globl _lu_zero
_lu_zero:
    .double 0.0
    .section .text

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
    # For double, sign bit is bit 63. AND with mask 0x7FFFFFFFFFFFFFFF
    movaps  (%_lu_abs_mask), %xmm1  # load mask
    andpd   %xmm0, %xmm1            # xmm1 = |A[k][k]|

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
    movaps  (%_lu_abs_mask), %xmm3
    andpd   %xmm2, %xmm3    # xmm3 = |A[i][k]|

    # Compare: if xmm3 > xmm1, then update
    # ucomisd xmm1, xmm3: compares xmm3 with xmm1
    # If xmm3 > xmm1, CF=0, ZF=0
    # If xmm3 == xmm1, ZF=1
    # If xmm3 < xmm1, CF=1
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
    # p is in r8
    # Store ipiv[k] = p
    movq    %r11, %rax
    imulq   $8, %rax        # rax = k * 8
    addq    %r14, %rax      # rax = address of ipiv[k]
    movq    %r8, (%rax)     # ipiv[k] = p

    # Check if A[p][k] != 0
    # Load A[p][k]
    movq    %r8, %rax
    imulq   %r12, %rax      # rax = p * n
    addq    %r11, %rax      # rax = p*n + k
    addq    %r13, %rax      # rax = address of A[p][k]
    movsd   (%rax), %xmm0   # xmm0 = A[p][k]

    # Check if xmm0 is zero
    movsd   (%_lu_zero), %xmm1
    ucomisd %xmm1, %xmm0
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
    # Reload A[k][k] as the pivot (after potential swap)
    movq    %r11, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    addq    %r13, %rax
    movsd   (%rax), %xmm0   # xmm0 = A[k][k] (the pivot)

    # Loop i from k+1 to n-1:
    #   A[i][k] = A[i][k] / A[k][k]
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
    # For each row i from k+1 to n-1:
    #   for each column j from k+1 to n-1:
    #       A[i][j] = A[i][j] - A[i][k] * A[k][j]

    leaq    1(%r11), %r9    # r9 = i (outer loop)

    .Louter_i:
    cmpq    %r12, %r9
    jge     .Lnext_k

    # For this i, load A[i][k]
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

    .size lu, .-lu
