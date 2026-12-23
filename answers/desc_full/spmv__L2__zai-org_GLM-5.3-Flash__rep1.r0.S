# spmv: y = M * x, M sparse CSR matrix
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 args:
#   rdi = nrows
#   rsi = ncols
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   y   = first stack argument at 8(%rsp) on entry

    .text
    .globl spmv
    .type  spmv, @function

spmv:
    push %rbx
    push %r12
    push %r13

    # y pointer from stack: entry rsp = R, y at R+8; after 3 pushes rsp = R-24
    mov  32(%rsp), %r13          # r13 = y

    mov  %rdi, %r10              # r10 = rows remaining
    test %r10, %r10
    jz   .Ldone

.Lrow_loop:
    mov  (%rdx), %r11            # r11 = rowptr[i]   (start index of row i)
    mov  8(%rdx), %rbx           # rbx = rowptr[i+1] (end index of row i)

    pxor  %xmm0, %xmm0           # xmm0 = accumulator = 0.0

    mov  %r11, %rax              # rax = k (nonzero index)
    cmp  %rbx, %rax
    jae  .Lstore                 # empty row -> y[i] = 0.0

.Linner_loop:
    mov  (%rcx,%rax,8), %r12     # r12 = col[k]
    vmovsd (%r9,%r12,8), %xmm1   # xmm1 = x[col[k]]
    vmulsd (%r8,%rax,8), %xmm1, %xmm1   # xmm1 = val[k] * x[col[k]]
    vaddsd %xmm1, %xmm0, %xmm0   # acc += that
    inc  %rax
    cmp  %rbx, %rax
    jb   .Linner_loop

.Lstore:
    vmovsd %xmm0, (%r13)         # y[i] = acc
    add  $8, %r13                # advance y
    add  $8, %rdx                # advance rowptr to next row
    dec  %r10
    jnz  .Lrow_loop

.Ldone:
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size spmv, .-spmv
