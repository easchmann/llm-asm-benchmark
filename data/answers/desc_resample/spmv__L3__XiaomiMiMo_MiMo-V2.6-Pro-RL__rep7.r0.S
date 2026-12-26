# spmv  --  sparse matrix-vector product, CSR format
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y);
#
# System V AMD64 argument registers at entry:
#   rdi = nrows   (also used as the row counter)
#   rsi = ncols   (not needed by the algorithm)
#   rdx = rowptr  (walking pointer, advanced by 8 each row)
#   rcx = col     (base pointer)
#   r8  = val     (base pointer)
#   r9  = x       (base pointer)
#   8(%rsp) = y   (7th argument; read as 16(%rsp) after saving rbx)
#
# Only rbx (callee saved) is used besides caller-saved registers,
# so it is pushed once and popped before returning.
#
# Accumulation is done strictly left-to-right over the nonzeros of a row
# (sum starts at +0.0), which matches the natural sequential computation.

    .section .note.GNU-stack,"",@progbits

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    pushq   %rbx
    movq    16(%rsp), %r11          # r11 = y (walking pointer)

    testq   %rdi, %rdi              # nrows >= 1 by definition, but be safe
    jle     .Ldone

    .p2align 4
.Lrow:
    movq    (%rdx), %rax            # start = rowptr[i]
    movq    8(%rdx), %rsi           # end   = rowptr[i+1]
    addq    $8, %rdx                # advance rowptr walker
    subq    %rax, %rsi              # cnt = end - start
    pxor    %xmm2, %xmm2            # sum = 0.0
    jle     .Lstore                 # empty row -> y[i] = 0.0

    leaq    (%rcx,%rax,8), %r10     # r10 = &col[start]
    leaq    (%r8,%rax,8), %rbx      # rbx = &val[start]

    cmpq    $4, %rsi
    jl      .Ltail                  # short rows: skip the unrolled loop

    .p2align 4
.Lbody:                             # process 4 nonzeros per iteration
    movq      (%r10), %rax
    movsd     (%r9,%rax,8), %xmm0   # x[col[k]]
    mulsd     (%rbx), %xmm0         # * val[k]
    addsd     %xmm0, %xmm2          # sum += ...

    movq      8(%r10), %rax
    movsd     (%r9,%rax,8), %xmm0
    mulsd     8(%rbx), %xmm0
    addsd     %xmm0, %xmm2

    movq      16(%r10), %rax
    movsd     (%r9,%rax,8), %xmm0
    mulsd     16(%rbx), %xmm0
    addsd     %xmm0, %xmm2

    movq      24(%r10), %rax
    movsd     (%r9,%rax,8), %xmm0
    mulsd     24(%rbx), %xmm0
    addsd     %xmm0, %xmm2

    addq      $32, %r10
    addq      $32, %rbx
    subq      $4, %rsi
    cmpq      $4, %rsi
    jge       .Lbody

.Ltail:                             # remaining 1..3 (or 0) nonzeros
    testq     %rsi, %rsi
    jz        .Lstore
.Ltailloop:
    movq      (%r10), %rax
    movsd     (%r9,%rax,8), %xmm0
    mulsd     (%rbx), %xmm0
    addsd     %xmm0, %xmm2
    addq      $8, %r10
    addq      $8, %rbx
    decq      %rsi
    jnz       .Ltailloop

.Lstore:
    movsd     %xmm2, (%r11)         # y[i] = sum
    addq      $8, %r11
    decq      %rdi                  # next row
    jnz       .Lrow

.Ldone:
    popq      %rbx
    ret
    .size   spmv, .-spmv
