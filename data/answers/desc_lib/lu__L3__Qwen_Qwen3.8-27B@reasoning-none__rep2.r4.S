    .text
    .globl lu
    .type lu, @function

    .align 16
.Lmask_abs:
    .quad 0x7FFFFFFF00000000
    .quad 0x7FFFFFFF00000000
.Lzero:
    .quad 0
    .quad 0

lu:
    # System V: rdi = n, rsi = A, rdx = ipiv
    movq  %rdi, %r10            # r10 = n
    movq  %rsi, %r11            # r11 = A
    movq  %rdx, %r12            # r12 = ipiv

    xorl  %eax, %eax            # default return 0
    testq %r10, %r10
    jle   .Ldone

    movq  %r10, %r8             # r8 = n (for row stride calculation)
    xorq  %r9, %r9              # k = 0

.Louter:
    # r9 = k
    movq  %r9, %r14             # r14 = best_row = k
    movq  %r9, %r15             # r15 = i = k
    xorpd %xmm0, %xmm0          # best_abs = 0.0
    movapd .Lmask_abs(%rip), %xmm3

.Lfind_pivot:
    # A[i][k] address = r11 + (i * n + k) * 8
    movq  %r15, %rax
    imulq %r10, %rax            # rax = i * n
    addq  %r9, %rax             # rax = i*n + k
    imulq $8, %rax              # rax = (i*n+k)*8
    leaq  (%r11, %rax), %rax   # rax = &A[i][k]

    movsd (%rax), %xmm1
    andpd %xmm3, %xmm1          # xmm1 = |A[i][k]|

    ucomisd %xmm0, %xmm1
    jp    .Lpivot_no_update
    jae   .Lpivot_no_update

    movapd %xmm1, %xmm0
    movq  %r15, %r14

.Lpivot_no_update:
    incq  %r15
    cmpq  %r10, %r15
    jl    .Lfind_pivot

    # Check if max is zero
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp    .Lskip_col
    jne   .Lskip_col

    # Max is zero: return k+1
    leaq  (%r9, $1), %rax
    ret

.Lskip_col:
    # Store ipiv[k] = p
    movq  %r9, %rax
    imulq $8, %rax
    leaq  (%r12, %rax), %rax
    movq  %r14, (%rax)

    # Swap rows k and p if k != p
    cmpq  %r9, %r14
    je    .Leliminate

    # Row k base = A + k*n*8
    movq  %r9, %rax
    imulq %r8, %rax
    imulq $8, %rax
    leaq  (%r11, %rax), %rax   # rax = &A[k][0]

    # Row p base = A + p*n*8
    movq  %r14, %rbx
    imulq %r8, %rbx
    imulq $8, %rbx
    leaq  (%r11, %rbx), %rbx   # rbx = &A[p][0]

    # Swap n doubles
    movq  %r10, %rcx            # rcx = n
    movq  %rax, %r15            # r15 = row_k_ptr
    movq  %rbx, %r16            # r16 = row_p_ptr

.Lswap_loop:
    testq %rcx, %rcx
    je    .Leliminate
    movsd (%r15), %xmm1
    movsd (%r16), %xmm2
    movsd %xmm2, (%r15)
    movsd %xmm1, (%r16)
    addq  $8, %r15
    addq  $8, %r16
    decq  %rcx
    jne   .Lswap_loop

.Leliminate:
    # Load A[k][k]
    movq  %r9, %rax
    imulq %r10, %rax
    addq  %r9, %rax
    imulq $8, %rax
    leaq  (%r11, %rax), %rax
    movsd (%rax), %xmm4         # xmm4 = A[k][k] = pivot

    # Row k base for columns k+1 to n-1
    movq  %r9, %rax
    imulq %r8, %rax
    imulq $8, %rax
    leaq  (%r11, %rax), %rax   # &A[k][0]
    leaq  (%r9, $1), %rbx
    imulq $8, %rbx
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
    imulq %r8, %rbx
    imulq $8, %rbx
    leaq  (%r11, %rbx), %rbx   # &A[i][0]

    # Load A[i][k], divide by pivot, store back
    movq  %r9, %rcx
    imulq $8, %rcx
    leaq  (%rbx, %rcx), %rcx   # &A[i][k]
    movsd (%rcx), %xmm5
    divsd %xmm4, %xmm5          # xmm5 = A[i][k] / A[k][k]
    movsd %xmm5, (%rcx)         # Store L[i][k]

    # Update row i for columns j = k+1 to n-1
    leaq  (%r9, $1), %rdx
    imulq $8, %rdx
    leaq  (%rbx, %rdx), %rdx   # rdx = &A[i][k+1]

    # Number of columns: n - k - 1
    movq  %r10, %rcx
    subq  %r9, %rcx
    decq  %rcx

    testq %rcx, %rcx
    je    .Lnext_row

    movq  %rax, %r17

.Lelim_col:
    movsd (%r17), %xmm6
    mulsd %xmm5, %xmm6
    movsd (%rdx), %xmm7
    subsd %xmm6, %xmm7
    movsd %xmm7, (%rdx)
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

    xorl  %eax, %eax
.Ldone:
    ret

    .size lu, .-lu
