/*
 * spmv - Sparse matrix-vector multiplication in CSR format
 * 
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 * 
 * System V calling convention:
 *   rdi = nrows
 *   rsi = ncols
 *   rdx = rowptr
 *   rcx = col
 *   r8  = val
 *   r9  = x
 *   [rsp] = y (7th argument)
 */

    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Load y from stack (7th argument)
    movq    8(%rsp), %r10       # r10 = y

    # Set up loop variables
    # rdi = nrows (count of rows)
    # rdx = rowptr (pointer to current row's start index)
    # r10 = y (pointer to current row's output)
    
    # We'll iterate through rows using rdi as the counter
    # rdx points to rowptr[i], we need rowptr[i] and rowptr[i+1]

    testq   %rdi, %rdi
    je      .Ldone              # if nrows == 0, done (but problem says >= 1)

.Lrow_loop:
    # Load rowptr[i] into rax (current k)
    movq    (%rdx), %rax        # rax = rowptr[i] = k
    # Load rowptr[i+1] into rsi (end position)
    movq    8(%rdx), %rsi       # rsi = rowptr[i+1] = end

    # Initialize sum to 0.0
    xorps   %xmm0, %xmm0

    # Inner loop: while k < end
.Linner_loop:
    cmpq    %rsi, %rax
    jae     .Lstore_row         # if k >= end, exit inner loop

    # Load col[k]: col is a pointer to long array, so address is col + 8*k
    movq    (%rcx,%rax,8), %r11 # r11 = col[k]

    # Load val[k]: val is a pointer to double array
    movsd   (%r8,%rax,8), %xmm1 # xmm1 = val[k]

    # Load x[col[k]]: x is a pointer to double array
    movsd   (%r9,%r11,8), %xmm2 # xmm2 = x[col[k]]

    # Multiply and add to sum
    mulsd   %xmm2, %xmm1        # xmm1 = val[k] * x[col[k]]
    addsd   %xmm1, %xmm0        # xmm0 += val[k] * x[col[k]]

    # Increment k
    incq    %rax

    # Loop back
    jmp     .Linner_loop

.Lstore_row:
    # Store sum to y[i]
    movsd   %xmm0, (%r10)

    # Advance pointers: rowptr by 1 element (8 bytes), y by 1 element (8 bytes)
    addq    $8, %rdx
    addq    $8, %r10

    # Decrement row counter
    decq    %rdi

    # Check if more rows
    testq   %rdi, %rdi
    jg      .Lrow_loop          # if rdi > 0, continue to next row

.Ldone:
    ret

    .size spmv, .-spmv
