.text
.globl spmv
.type spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Arguments (SysV AMD64):
#   rdi = nrows
#   rsi = ncols        (unused for computation; repurposed to hold y ptr)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   y (7th arg) is passed on the stack at [rsp+8] on entry.
#
# Register usage inside the function:
#   rdi = rows remaining (loop counter, counts down to 0)
#   rdx = pointer walking through rowptr (advances by 8 each row)
#   rcx = col base pointer (fixed)
#   r8  = val base pointer (fixed)
#   r9  = x base pointer (fixed)
#   rsi = y pointer (advances by 8 each row)
#   r10 = k, current nonzero index for the row (start -> end)
#   r11 = end index (rowptr[i+1]) for the row
#   rax = temporary column index
#   xmm0 = accumulator
#   xmm1, xmm2 = temporaries
#
# All registers used are caller-saved / argument registers, so no
# callee-saved registers need to be preserved and no stack frame is needed.

spmv:
    movq    8(%rsp), %rsi      # rsi = y (7th argument, from the stack)
    movq    (%rdx), %r10       # r10 = rowptr[0] = start index for row 0

.Lrowloop:
    testq   %rdi, %rdi
    jz      .Ldone

    addq    $8, %rdx
    movq    (%rdx), %r11       # r11 = rowptr[i+1] = end index for this row

    xorpd   %xmm0, %xmm0       # accumulator = 0.0

.Lkloop:
    cmpq    %r11, %r10
    jge     .Lkdone

    movq    (%rcx,%r10,8), %rax    # rax = col[k]
    movsd   (%r8,%r10,8), %xmm1    # xmm1 = val[k]
    movsd   (%r9,%rax,8), %xmm2    # xmm2 = x[col[k]]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r10
    jmp     .Lkloop

.Lkdone:
    movsd   %xmm0, (%rsi)      # y[i] = accumulator
    addq    $8, %rsi

    movq    %r11, %r10         # start index for next row = end of this row
    decq    %rdi
    jmp     .Lrowloop

.Ldone:
    ret

.size spmv, .-spmv
