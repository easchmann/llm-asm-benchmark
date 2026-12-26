/* spmv.S - CSR sparse matrix-vector product: y = M * x
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y);
 *
 * System V AMD64 ABI:
 *   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
 *   r8 = val, r9 = x, 8(%rsp) on entry = y
 */

    .text
    .globl  spmv
    .type   spmv, @function

spmv:
    movq    8(%rsp), %r10           # r10 = y (7th argument, on the stack)
    pushq   %rbx                    # rbx is callee-saved; used for row end
    xorl    %r11d, %r11d            # i = 0
    testq   %rdi, %rdi
    jle     .Ldone                  # nrows <= 0: nothing to do

.Lrow:
    movq    (%rdx,%r11,8), %rax     # k   = rowptr[i]
    movq    8(%rdx,%r11,8), %rbx    # end = rowptr[i+1]
    xorpd   %xmm0, %xmm0            # sum = 0.0
    cmpq    %rbx, %rax
    jge     .Lstore                 # empty row

.Lnz:
    movq    (%rcx,%rax,8), %rsi     # j = col[k]
    movsd   (%r8,%rax,8), %xmm1     # v = val[k]
    mulsd   (%r9,%rsi,8), %xmm1     # v *= x[j]
    addsd   %xmm1, %xmm0            # sum += v
    incq    %rax                    # ++k
    cmpq    %rbx, %rax
    jl      .Lnz

.Lstore:
    movsd   %xmm0, (%r10,%r11,8)    # y[i] = sum
    incq    %r11                    # ++i
    cmpq    %rdi, %r11
    jl      .Lrow

.Ldone:
    popq    %rbx
    ret

    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
