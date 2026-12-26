    .text
    .p2align 4
    .globl lu
    .type lu, @function
lu:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              # r12 = n
    movq    %rdx, %r14              # r14 = ipiv
    movq    %rsi, %rbp              # rbp = start of current row k
    shlq    $3, %rdi                # rdi = row stride in bytes
    xorl    %ebx, %ebx              # rbx = return information, initially 0
    xorl    %r15d, %r15d            # r15 = k
    movapd  .Labsolute_mask(%rip), %xmm5

.Lcolumn_loop:
    cmpq    %r12, %r15
    jae     .Lfinished

    # r8 = &A[k*n+k]
    leaq    (%rbp,%r15,8), %r8

    # Find the first row having the largest absolute entry in column k.
    movsd   (%r8), %xmm0
    andpd   %xmm5, %xmm0            # xmm0 = current maximum absolute value
    movq    %r15, %r9               # r9 = p
    leaq    1(%r15), %rcx           # rcx = candidate row index
    leaq    (%r8,%rdi), %rsi        # candidate entry in the next row

.Lpivot_search:
    cmpq    %r12, %rcx
    jae     .Lpivot_found

    movsd   (%rsi), %xmm1
    andpd   %xmm5, %xmm1
    ucomisd %xmm0, %xmm1            # candidate > maximum?
    jbe     .Lpivot_next            # strict comparison preserves the first tie
    movapd  %xmm1, %xmm0
    movq    %rcx, %r9

.Lpivot_next:
    addq    %rdi, %rsi
    incq    %rcx
    jmp     .Lpivot_search

.Lpivot_found:
    movq    %r9, (%r14,%r15,8)      # ipiv[k] = p

    # The absolute value is zero exactly when its masked bit pattern is zero.
    movq    %xmm0, %rax
    testq   %rax, %rax
    jne     .Lnonzero_pivot

    testq   %rbx, %rbx
    jne     .Lnext_column
    leaq    1(%r15), %rbx           # record the first zero-pivot column
    jmp     .Lnext_column

.Lnonzero_pivot:
    cmpq    %r9, %r15
    je      .Lrows_ready

    # Form the address of row p relative to row k.
    movq    %r9, %rax
    subq    %r15, %rax
    imulq   %rdi, %rax
    leaq    (%rbp,%rax), %r10       # r10 = start of row p

    # Swap rows k and p over their full length.
    xorl    %ecx, %ecx
.Lswap_loop:
    movq    (%rbp,%rcx,8), %rax
    movq    (%r10,%rcx,8), %rdx
    movq    %rdx, (%rbp,%rcx,8)
    movq    %rax, (%r10,%rcx,8)
    incq    %rcx
    cmpq    %r12, %rcx
    jb      .Lswap_loop

.Lrows_ready:
    leaq    1(%r15), %r11           # r11 = i = k + 1
    leaq    (%rbp,%rdi), %r10       # r10 = start of row i

.Lelimination_row_loop:
    cmpq    %r12, %r11
    jae     .Lnext_column

    # Compute and store L(i,k).
    movsd   (%r10,%r15,8), %xmm1
    divsd   (%r8), %xmm1
    movsd   %xmm1, (%r10,%r15,8)

    # Number of columns to the right of k.
    movq    %r12, %rcx
    subq    %r15, %rcx
    decq    %rcx
    testq   %rcx, %rcx
    je      .Lnext_elimination_row

    leaq    8(%r8), %rdx                    # &U[k,k+1]
    leaq    8(%r10,%r15,8), %rsi            # &A[i,k+1]

.Lupdate_loop:
    movsd   (%rdx), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%rsi), %xmm3
    subsd   %xmm2, %xmm3
    movsd   %xmm3, (%rsi)
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rcx
    jne     .Lupdate_loop

.Lnext_elimination_row:
    addq    %rdi, %r10
    incq    %r11
    jmp     .Lelimination_row_loop

.Lnext_column:
    incq    %r15
    addq    %rdi, %rbp
    jmp     .Lcolumn_loop

.Lfinished:
    movq    %rbx, %rax
    popq    %r15
    popq    %r14
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size lu, .-lu

    .section .rodata
    .p2align 4
.Labsolute_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
