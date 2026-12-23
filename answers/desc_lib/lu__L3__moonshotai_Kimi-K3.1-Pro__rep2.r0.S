    .text
    .globl lu
    .type lu, @function
lu:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r12 = n, r13 = A, r14 = ipiv
    # rbp = row stride in bytes, r15 = k, rbx = return value/info
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %r12, %rbp
    shlq    $3, %rbp
    xorl    %r15d, %r15d
    xorl    %ebx, %ebx

.Lcolumn_loop:
    cmpq    %r12, %r15
    jge     .Ldone

    # r8 = address of row k, r9 = address of A[k,k]
    movq    %r15, %rax
    imulq   %rbp, %rax
    leaq    (%r13,%rax), %r8
    leaq    (%r8,%r15,8), %r9

    # Start the pivot search at row k.  Clearing the sign bit computes fabs.
    movq    %r15, %r10                 # r10 = p
    movsd   (%r9), %xmm0
    movq    %xmm0, %rax
    btrq    $63, %rax
    movq    %rax, %xmm0                # xmm0 = current maximum

    leaq    1(%r15), %r11              # r11 = i = k + 1
    cmpq    %r12, %r11
    jge     .Lpivot_found
    leaq    (%r9,%rbp), %rcx           # &A[k+1,k]

.Lpivot_loop:
    movsd   (%rcx), %xmm1
    movq    %xmm1, %rax
    btrq    $63, %rax
    movq    %rax, %xmm1                # candidate absolute value

    # Keep the first row on ties: replace the maximum only for a strict >.
    ucomisd %xmm0, %xmm1
    jbe     .Lpivot_next
    movapd  %xmm1, %xmm0
    movq    %r11, %r10

.Lpivot_next:
    incq    %r11
    addq    %rbp, %rcx
    cmpq    %r12, %r11
    jl      .Lpivot_loop

.Lpivot_found:
    movq    %r10, (%r14,%r15,8)        # ipiv[k] = p

    # An absolute value has zero bits exactly when it is +/- zero.
    movq    %xmm0, %rax
    testq   %rax, %rax
    jz      .Lsingular_column

    # Swap rows k and p over their full length.
    cmpq    %r15, %r10
    je      .Lrows_swapped

    movq    %r10, %rax
    imulq   %rbp, %rax
    leaq    (%r13,%rax), %rdx          # rdx = address of row p

    movq    %r12, %rax
    andq    $-2, %rax                  # number of columns handled in pairs
    xorl    %edi, %edi
    testq   %rax, %rax
    jz      .Lswap_tail

.Lswap_pairs:
    movupd  (%r8,%rdi,8), %xmm0
    movupd  (%rdx,%rdi,8), %xmm1
    movupd  %xmm1, (%r8,%rdi,8)
    movupd  %xmm0, (%rdx,%rdi,8)
    addq    $2, %rdi
    cmpq    %rax, %rdi
    jb      .Lswap_pairs

.Lswap_tail:
    cmpq    %r12, %rdi
    jae     .Lrows_swapped
    movsd   (%r8,%rdi,8), %xmm0
    movsd   (%rdx,%rdi,8), %xmm1
    movsd   %xmm1, (%r8,%rdi,8)
    movsd   %xmm0, (%rdx,%rdi,8)

.Lrows_swapped:
    movsd   (%r9), %xmm0               # diagonal divisor after the swap

    leaq    1(%r15), %r11              # first row below the diagonal
    cmpq    %r12, %r11
    jge     .Ladvance_column

    leaq    (%r9,%rbp), %rcx           # &A[k+1,k]
    leaq    8(%r9), %r10               # &A[k,k+1]

    # rsi = n-k-1, the number of columns to the right of column k.
    movq    %r12, %rsi
    subq    %r15, %rsi
    decq    %rsi
    movq    %rsi, %rax
    andq    $-2, %rax                  # pair count for this column

.Leliminate_row:
    # Form and store the multiplier A[i,k] / A[k,k].
    movsd   (%rcx), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx)
    unpcklpd %xmm1, %xmm1              # duplicate multiplier into both lanes

    xorl    %edi, %edi
    testq   %rax, %rax
    jz      .Lupdate_tail

    # Update two consecutive columns at a time, without fused operations.
.Lupdate_pairs:
    movupd  (%r10,%rdi,8), %xmm2       # two entries of pivot row
    movupd  8(%rcx,%rdi,8), %xmm3      # corresponding entries of row i
    mulpd   %xmm1, %xmm2
    subpd   %xmm2, %xmm3
    movupd  %xmm3, 8(%rcx,%rdi,8)
    addq    $2, %rdi
    cmpq    %rax, %rdi
    jb      .Lupdate_pairs

.Lupdate_tail:
    cmpq    %rsi, %rdi
    jae     .Lrow_done
    movsd   (%r10,%rdi,8), %xmm2
    movsd   8(%rcx,%rdi,8), %xmm3
    mulsd   %xmm1, %xmm2
    subsd   %xmm2, %xmm3
    movsd   %xmm3, 8(%rcx,%rdi,8)

.Lrow_done:
    incq    %r11
    addq    %rbp, %rcx                 # next row, still at column k
    cmpq    %r12, %r11
    jl      .Leliminate_row
    jmp     .Ladvance_column

.Lsingular_column:
    # Record only the first singular column; do not swap or eliminate here.
    testq   %rbx, %rbx
    jne     .Ladvance_column
    leaq    1(%r15), %rbx

.Ladvance_column:
    incq    %r15
    jmp     .Lcolumn_loop

.Ldone:
    movq    %rbx, %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size lu, .-lu
    .section .note.GNU-stack,"",@progbits
