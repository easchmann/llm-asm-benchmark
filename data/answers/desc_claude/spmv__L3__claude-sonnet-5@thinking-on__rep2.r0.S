    .text
    .globl spmv
    .type spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Arguments (SysV AMD64):
#   rdi = nrows
#   rsi = ncols   (unused)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   y   = 7th argument, passed on the stack

spmv:
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # After 4 pushes (32 bytes), the return address is at [rsp+32],
    # and the 7th argument (y) which was originally at [rsp+8] is
    # now at [rsp+40].
    movq    40(%rsp), %r11          # r11 = y base pointer

    xorq    %rax, %rax              # rax = i = 0
    movq    (%rdx), %r12            # r12 = start = rowptr[0]

.loop_rows:
    cmpq    %rdi, %rax
    jge     .done

    movq    8(%rdx,%rax,8), %r13    # r13 = end = rowptr[i+1]

    xorpd   %xmm0, %xmm0            # xmm0 = sum = 0.0
    movq    %r12, %r14              # r14 = j = start

.loop_nnz:
    cmpq    %r13, %r14
    jge     .store_y

    movq    (%rcx,%r14,8), %r15     # r15 = colidx = col[j]
    movsd   (%r8,%r14,8), %xmm1     # xmm1 = val[j]
    movsd   (%r9,%r15,8), %xmm2     # xmm2 = x[colidx]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r14
    jmp     .loop_nnz

.store_y:
    movsd   %xmm0, (%r11,%rax,8)    # y[i] = sum
    movq    %r13, %r12              # next row's start = this row's end
    incq    %rax
    jmp     .loop_rows

.done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret

    .size spmv, .-spmv
