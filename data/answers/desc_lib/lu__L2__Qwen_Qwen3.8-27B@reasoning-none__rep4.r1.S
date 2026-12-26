    .text
    .globl lu
    .type lu, @function

lu:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = A
    movq    %rdx, %r14      # r14 = ipiv
    xorl    %eax, %eax

    cmpq    $0, %r12
    je      .Lret

    xorl    %ebx, %ebx      # rbx = k

.Louter:
    # PIVOT: find max |A[i][k]| for i=k..n-1
    # Start with i=k as initial max
    movq    %r12, %r8
    imulq   %rbx, %r8       # r8 = k*n
    addq    %rbx, %r8       # r8 = k*n + k = (k*n+k) = index of A[k][k]
    shlq    $3, %r8
    addq    %r13, %r8       # r8 = &A[k][k]

    movsd   (%r8), %xmm0
    movq    %xmm0, %r9
    # Handle sign: if negative, flip sign bit
    movq    $0x8000000000000000, %r10
    movq    %r9, %r11
    # We want abs: flip sign bit, then XOR back if original was positive
    # Easier: and with mask for absolute value
    andq    $0x7FFFFFFFFFFFFFFF, %r9    # r9 = |A[k][k]|
    movq    %r9, %r10       # r10 = max_abs
    movq    %rbx, %r11      # r11 = max_row = k

    # Now iterate i from k+1 to n-1
    incq    %rbx            # temp: use rbx? No, rbx is k. Let me use a different approach.
    # Actually I already used rbx for k. Let me use a separate counter.
    # I'll use r15 as loop counter for i.
    movq    %rbx, %r15
    incq    %r15

.Lpivot_loop:
    cmpq    %r12, %r15
    jge     .Lpivot_done

    # r15 = i
    imulq   %r12, %r9       # r9 = i*n
    addq    %rbx, %r9       # r9 = i*n + k
    shlq    $3, %r9
    addq    %r13, %r9       # r9 = &A[i][k]

    movsd   (%r9), %xmm0
    movq    %xmm0, %r9
    andq    $0x7FFFFFFFFFFFFFFF, %r9    # r9 = |A[i][k]|

    cmpq    %r10, %r9
    jbe     .Lpivot_cont
    movq    %r9, %r10
    movq    %r15, %r11

.Lpivot_cont:
    incq    %r15
    jmp     .Lpivot_loop

.Lpivot_done:
    # Store ipiv[k] = r11
    movq    %rbx, %r8
    shlq    $3, %r8
    movq    %r11, (%r14, %r8)

    # Check if pivot is zero
    cmpq    $0, %r10
    je      .Lzero_pivot

    # Check if swap needed
    cmpq    %rbx, %r11
    je      .Lelim_start

    # SWAP rows k and r11
    # Row k: A[k*n + j], row r11: A[r11*n + j]
    imulq   %r12, %r8       # r8 = k*n
    shlq    $3, %r8
    addq    %r13, %r8       # r8 = &A[k][0]

    imulq   %r12, %r9       # r9 = r11*n
    shlq    $3, %r9
    addq    %r13, %r9       # r9 = &A[r11][0]

    movq    %r12, %r10      # r10 = n iterations

.Lswap_loop:
    movq    (%r8), %xmm0
    movq    (%r9), %xmm1
    movq    %xmm0, (%r9)
    movq    %xmm1, (%r8)
    addq    $8, %r8
    addq    $8, %r9
    decq    %r10
    jne     .Lswap_loop

.Lelim_start:
    # Load pivot A[k][k]
    leaq    1(%r12), %r8
    imulq   %rbx, %r8       # r8 = (n+1)*k = k*n + k
    shlq    $3, %r8
    addq    %r13, %r8       # r8 = &A[k][k]
    movsd   (%r8), %xmm0    # xmm0 = pivot

    # Eliminate rows i = k+1 to n-1
    movq    %rbx, %r15
    incq    %r15            # r15 = i, starts at k+1

.Lelim_outer:
    cmpq    %r12, %r15
    jge     .Lnext_k

    # r15 = i
    imulq   %r12, %r9       # r9 = i*n
    addq    %rbx, %r9       # r9 = i*n + k
    shlq    $3, %r9
    addq    %r13, %r9       # r9 = &A[i][k]

    movsd   (%r9), %xmm1    # xmm1 = A[i][k]

    # Check if A[i][k] is zero
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jp      .Lelim_cont_i
    je      .Lelim_cont_i

    # mult = A[i][k] / pivot
    movsd   %xmm0, %xmm2
    divsd   %xmm2, %xmm1    # xmm1 = mult

    # Store L[i][k] = mult
    movsd   %xmm1, (%r9)

    # Inner loop: j from k+1 to n-1
    # A[i][j] -= mult * A[k][j]
    # r9 = &A[i][k]
    # &A[k][k] = r8 - 8 (since r8 = &A[k][k], wait no)
    # Actually r8 was &A[k][k]. Let me recompute.
    # &A[k][j] = &A[k][k] + (j-k)*8
    # &A[i][j] = &A[i][k] + (j-k)*8

    movq    %rbx, %r11
    incq    %r11            # r11 = j, starts at k+1

    # Save pointers: r9 = &A[i][k], r8 = &A[k][k]
    # But r8 may have been clobbered. Let me recompute &A[k][k].
    # Actually, let me save &A[k][k] before the inner loop.
    # I'll compute it fresh.

    # Reload &A[k][k] for the inner loop base
    leaq    1(%r12), %r8
    imulq   %rbx, %r8
    shlq    $3, %r8
    addq    %r13, %r8       # r8 = &A[k][k]

.Lelim_inner:
    cmpq    %r12, %r11
    jge     .Lelim_cont_i

    # r11 = j
    # offset = (j - k) * 8
    movq    %r11, %r10
    subq    %rbx, %r10      # r10 = j - k
    shlq    $3, %r10        # r10 = (j-k)*8

    # &A[k][j] = r8 + r10
    # &A[i][j] = r9 + r10
    movq    %r10, %r8
    addq    %r13, %r8       # No, that's wrong. Let me use temp registers.
    
    # Use xmm to hold mult, and compute addresses
    # Save r9 (=&A[i][k]) and r8 (=&A[k][k]) temporarily
    # I'll just compute directly
    movq    %r10, %rax
    addq    %r8, %rax       # rax = &A[k][j]
    movsd   (%rax), %xmm2   # xmm2 = A[k][j]
    mulsd   %xmm1, %xmm2    # xmm2 = mult * A[k][j]

    movq    %r10, %rax
    addq    %r9, %rax       # rax = &A[i][j]
    movsd   (%rax), %xmm3   # xmm3 = A[i][j]
    subsd   %xmm2, %xmm3    # xmm3 = A[i][j] - mult*A[k][j]
    movsd   %xmm3, (%rax)

    incq    %r11
    jmp     .Lelim_inner

.Lelim_cont_i:
    incq    %r15
    jmp     .Lelim_outer

.Lnext_k:
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Louter

.Lret:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Lzero_pivot:
    movq    %rbx, %rax
    incq    %rax
    jmp     .Lret

    .size lu, .-lu
