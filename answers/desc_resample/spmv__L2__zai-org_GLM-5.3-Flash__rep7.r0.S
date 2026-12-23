# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Computes y = M x for a CSR matrix M (nrows x ncols).
# Only SSE2 instructions are used (allowed subset: SSE2/AVX/AVX2).
#
# System V AMD64 calling convention:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#   r8 = val, r9 = x, 8+... y on stack.

    .text
    .globl spmv
    .type spmv, @function
spmv:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdx, %r12              # r12 = rowptr
    mov  %rcx, %r13              # r13 = col
    mov  %r8,  %r14              # r14 = val
    mov  %r9,  %r15              # r15 = x
    mov  64(%rbp), %rbx          # rbx = y  (7th argument on stack)

    # Iterate rows from last to first. Keep the row's end index in r10;
    # rowptr[i+1] of the current row equals the previous start index.
    mov  (%r12,%rdi,8), %r10     # r10 = rowptr[nrows]  (end of last row)
    mov  %rdi, %r11              # r11 = i (row counter, counted down)

row_loop:
    dec  %r11                    # i--
    js   done                    # if i < 0, all rows done

    mov  (%r12,%r11,8), %rsi     # rsi = p = rowptr[i]
    mov  %r10, %rcx
    sub  %rsi, %rcx              # rcx = count = rowptr[i+1] - rowptr[i]
    mov  %rsi, %r10              # remember p as end index for next row

    pxor %xmm0, %xmm0            # accumulator A (even positions)
    pxor %xmm1, %xmm1            # accumulator B (odd positions), breaks dependency chain

inner:
    cmp  $2, %rcx
    jb   tail

    movsd (%r14,%rsi,8), %xmm2   # val[k]
    mov   (%r13,%rsi,8), %rax    # col[k]
    mulsd (%r15,%rax,8), %xmm2   # val[k] * x[col[k]]
    addsd %xmm2, %xmm0

    movsd 8(%r14,%rsi,8), %xmm2  # val[k+1]
    mov   8(%r13,%rsi,8), %rax   # col[k+1]
    mulsd (%r15,%rax,8), %xmm2
    addsd %xmm2, %xmm1

    add  $2, %rsi
    sub  $2, %rcx
    jmp  inner

tail:
    test %rcx, %rcx
    jz   combine
    movsd (%r14,%rsi,8), %xmm2   # one leftover nonzero
    mov   (%r13,%rsi,8), %rax
    mulsd (%r15,%rax,8), %xmm2
    addsd %xmm2, %xmm0

combine:
    addsd %xmm1, %xmm0           # total sum of the row
    movsd %xmm0, (%rbx,%r11,8)   # y[i] = sum
    jmp  row_loop

done:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
    .size spmv, .-spmv
