    .text
    .globl tri_left_apply
    .type tri_left_apply, @function
tri_left_apply:
    # Arguments:
    #   rdi  = X
    #   rsi  = cols
    #   rdx  = L
    #   xmm0 = factor
    #   rcx  = dim
    #
    # Process columns independently and rows from top to bottom.  When row i
    # is overwritten, every later row k > i needed for subsequent results is
    # still unmodified.
    #
    # For row i:
    #   X[i] = factor * (X[i] + sum_{k=i+1}^{dim-1} L[k,i] * X[k])

    movq    %rsi, %r9              # number of columns remaining
    movq    %rdi, %r8              # current X element; advances continuously

    leaq    1(%rcx), %rsi
    salq    $3, %rsi               # byte distance between successive L starts
                                   # (dim + 1) * sizeof(double)

.Lcolumn_loop:
    movq    %rcx, %r10             # rows remaining, including current row
    leaq    8(%rdx), %r11          # &L[1,0]; strictly lower entries only

.Lrow_loop:
    movsd   (%r8), %xmm1           # accumulator = X[current row]

    movq    $1, %rax               # relative row index k = 1
    cmpq    %r10, %rax
    jae     .Lscale_row             # no strictly lower coefficients remain

.Ldot_loop:
    # Coefficients in the current column of L are contiguous.
    movsd   -8(%r11,%rax,8), %xmm2
    mulsd   (%r8,%rax,8), %xmm2
    addsd   %xmm2, %xmm1

    incq    %rax
    cmpq    %r10, %rax
    jb      .Ldot_loop

.Lscale_row:
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r8)

    addq    $8, %r8                # next row of X
    addq    %rsi, %r11             # next column's first used L entry
    decq    %r10
    jnz     .Lrow_loop

    # r8 now points at the first row of the next column of X.
    decq    %r9
    jnz     .Lcolumn_loop

    ret
    .size tri_left_apply, .-tri_left_apply

    .section .note.GNU-stack,"",@progbits
