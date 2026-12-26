/*
 * spmv: sparse matrix-vector multiply (CSR format)
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V x86-64 calling convention:
 *   rdi = nrows
 *   rsi = ncols
 *   rdx = rowptr
 *   rcx = col
 *   r8  = val
 *   r9  = x
 *   y   = 8(%rsp)
 */

    .text
    .globl spmv
    .type spmv, @function

spmv:
    pushq   %rbp
    movq    %rsp, %rbp

    # Load y from stack
    movq    8(%rbp), %r10        # r10 = y

    # rdi = nrows (row counter)
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x

    # We'll iterate over rows.
    # r10 points to y[i], advanced by 8 each iteration
    # rdx points to rowptr[i], advanced by 8 each iteration
    # rdi counts remaining rows

1:
    testq   %rdi, %rdi
    jle     3f                   # done with all rows

    # Load rowptr[i] into rax (k = start of nonzeros for row i)
    movq    (%rdx), %rax         # rax = rowptr[i]

    # Load rowptr[i+1] into rsi (end of nonzeros for row i)
    movq    8(%rdx), %rsi        # rsi = rowptr[i+1]

    # Initialize sum to 0.0
    xorpd   %xmm0, %xmm0         # xmm0 = 0.0

    # Inner loop: accumulate val[k] * x[col[k]] for k = rax to rsi-1
    # rax = current index k
    # rsi = end (exclusive)

2:
    cmpq    %rax, %rsi
    jae     4f                   # k >= end, done with inner loop

    # Load col[k]: col is at rcx, each element is 8 bytes
    # col[k] is at rcx + 8*k
    movq    %rax, %r11
    salq    $3, %r11             # r11 = k * 8
    movq    (%rcx, %r11), %r11   # r11 = col[k]

    # Load x[col[k]]: x is at r9, x[j] is at r9 + 8*j
    salq    $3, %r11             # r11 = col[k] * 8
    movsd   (%r9, %r11), %xmm1   # xmm1 = x[col[k]]

    # Load val[k]: val is at r8, val[k] is at r8 + 8*k
    movq    %rax, %r11
    salq    $3, %r11             # r11 = k * 8
    movsd   (%r8, %r11), %xmm2   # xmm2 = val[k]

    # Multiply and accumulate: sum += val[k] * x[col[k]]
    mulsd   %xmm1, %xmm2         # xmm2 = val[k] * x[col[k]]
    addsd   %xmm2, %xmm0         # xmm0 += xmm2

    # Advance k
    addq    $1, %rax

    jmp     2b

    # Store sum to y[i]
4:
    movsd   %xmm0, (%r10)        # y[i] = sum

    # Advance pointers and counters
    addq    $8, %rdx             # rowptr[i+1]
    addq    $8, %r10             # y[i+1]
    decq    %rdi                 # one more row done

    jmp     1b

    # Epilogue
3:
    popq    %rbp
    ret

    .size spmv, .-spmv
