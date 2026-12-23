# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 calling convention:
#   rdi = nrows
#   rsi = ncols            (not needed beyond validity)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   8(%rsp) = y  (7th argument, on the stack)
#
# Register usage inside the routine:
#   rax : k, running index into col / val
#   rbx : column index fetched from col[k]
#   r10 : y pointer
#   r11 : i, current row
#   xmm0: row accumulator
#   xmm1: temporary product
#   xmm3: zero constant

    .text
    .globl spmv
    .type  spmv, @function

spmv:
    push %rbx                    # save callee-saved register

    mov  16(%rsp), %r10          # y (8(%rsp) + 8 for the pushed rbx)
    xor  %r11d, %r11d            # i = 0
    xorps %xmm3, %xmm3           # zero constant for empty rows

.Lrow_loop:
    test %rdi, %rdi              # any rows left?
    jle  .Ldone

    mov  (%rdx,%r11,8), %rax     # k = rowptr[i]      (start of row)
    mov  8(%rdx,%r11,8), %rsi   # end = rowptr[i+1]

    movapd %xmm3, %xmm0          # acc = 0.0

    cmp  %rsi, %rax              # if k >= end, row is empty
    jae  .Lstore

.Lk_loop:
    mov  (%rcx,%rax,8), %rbx    # idx = col[k]
    movsd (%r9,%rbx,8), %xmm1   # t = x[col[k]]
    mulsd (%r8,%rax,8), %xmm1   # t = t * val[k]
    addsd %xmm1, %xmm0           # acc += t
    inc  %rax                    # k++
    cmp  %rsi, %rax
    jb   .Lk_loop

.Lstore:
    movsd %xmm0, (%r10,%r11,8)  # y[i] = acc
    inc  %r11                    # i++
    dec  %rdi                    # remaining rows--
    jmp  .Lrow_loop

.Ldone:
    pop  %rbx
    ret

    .size spmv, .-spmv
