    .text
    .globl lu
    .type lu, @function

lu:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = A, rdx = ipiv
    # r8  = k
    # r9  = return value (first singular column + 1, or zero)
    # r10 = row stride in bytes
    # r11 = pointer to row k
    xorl    %r8d, %r8d
    xorl    %r9d, %r9d
    leaq    (,%rdi,8), %r10
    movq    %rsi, %r11

    # xmm2 contains the absolute-value mask in its low 64 bits.
    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm2

.Lcolumn_loop:
    # Search column k for the first entry of maximum absolute value.
    # r12 = p, rbx = pointer to row p, r15 = byte offset of column k.
    movq    %r8, %r12
    movq    %r11, %rbx
    leaq    (,%r8,8), %r15

    movsd   (%r11,%r15), %xmm0
    andpd   %xmm2, %xmm0             # xmm0 = current maximum

    leaq    1(%r8), %r14             # i = k + 1
    cmpq    %rdi, %r14
    jge     .Lpivot_search_done

    leaq    (%r11,%r10), %r13        # pointer to row i

.Lpivot_search_loop:
    movsd   (%r13,%r15), %xmm1
    andpd   %xmm2, %xmm1             # candidate absolute value

    # Update only for a strict improvement, preserving the first row on ties.
    ucomisd %xmm0, %xmm1
    jbe     .Lpivot_no_update

    movapd  %xmm1, %xmm0
    movq    %r14, %r12
    movq    %r13, %rbx

.Lpivot_no_update:
    incq    %r14
    addq    %r10, %r13
    cmpq    %rdi, %r14
    jl      .Lpivot_search_loop

.Lpivot_search_done:
    movq    %r12, (%rdx,%r8,8)        # ipiv[k] = p

    # A zero maximum makes this a singular column.  NaN, if encountered,
    # follows the non-zero path, as it would with a C floating-point compare.
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm0
    jp      .Lhave_nonzero_pivot
    je      .Lzero_column

.Lhave_nonzero_pivot:
    # Swap the complete rows k and p when they differ.
    cmpq    %r8, %r12
    je      .Lrow_swap_done

    xorl    %eax, %eax                # j = 0

.Lrow_swap_loop:
    movsd   (%r11,%rax,8), %xmm0
    movsd   (%rbx,%rax,8), %xmm1
    movsd   %xmm1, (%r11,%rax,8)
    movsd   %xmm0, (%rbx,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lrow_swap_loop

.Lrow_swap_done:
    # Keep the diagonal divisor in xmm4 throughout this column's elimination.
    movsd   (%r11,%r15), %xmm4

    leaq    1(%r8), %r14             # i = k + 1
    cmpq    %rdi, %r14
    jge     .Lnext_column

    leaq    (%r11,%r10), %r13        # pointer to row i

.Lelimination_row_loop:
    # Form and store L(i,k).
    movsd   (%r13,%r15), %xmm0
    divsd   %xmm4, %xmm0
    movsd   %xmm0, (%r13,%r15)

    leaq    1(%r8), %rax             # j = k + 1
    cmpq    %rdi, %rax
    jge     .Lelimination_row_done

.Lupdate_row_loop:
    # A(i,j) = A(i,j) - L(i,k) * U(k,j).
    movsd   (%r11,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%r13,%rax,8), %xmm3
    subsd   %xmm1, %xmm3
    movsd   %xmm3, (%r13,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lupdate_row_loop

.Lelimination_row_done:
    incq    %r14
    addq    %r10, %r13
    cmpq    %rdi, %r14
    jl      .Lelimination_row_loop
    jmp     .Lnext_column

.Lzero_column:
    # Record only the first singular column.
    testq   %r9, %r9
    jne     .Lnext_column
    leaq    1(%r8), %r9

.Lnext_column:
    incq    %r8
    addq    %r10, %r11
    cmpq    %rdi, %r8
    jl      .Lcolumn_loop

    movq    %r9, %rax

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size lu, .-lu
    .section .note.GNU-stack,"",@progbits
