/* void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 arguments:
 *   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,      y on stack at 8(%rsp) at entry
 *
 * Scalar SSE2 implementation. Each row is summed in the same order as the
 * naive reference loop, so results match it bit-for-bit.
 */

        .text
        .globl  spmv
        .type   spmv, @function

spmv:
        movq    8(%rsp), %r10           # r10 = y (7th argument)
        pushq   %rbx                    # rbx is callee-saved; holds column index
        xorl    %esi, %esi              # i = 0

.Lrow:
        cmpq    %rdi, %rsi              # if i >= nrows, done
        jge     .Ldone

        movq    (%rdx,%rsi,8), %rax     # k   = rowptr[i]
        movq    8(%rdx,%rsi,8), %r11    # end = rowptr[i+1]
        xorpd   %xmm0, %xmm0            # sum = 0.0

.Lnz:
        cmpq    %r11, %rax              # if k >= end, row finished
        jge     .Lstore

        movq    (%rcx,%rax,8), %rbx     # j = col[k]
        movsd   (%r8,%rax,8), %xmm1     # v = val[k]
        mulsd   (%r9,%rbx,8), %xmm1     # v *= x[j]
        addsd   %xmm1, %xmm0            # sum += v
        incq    %rax
        jmp     .Lnz

.Lstore:
        movsd   %xmm0, (%r10,%rsi,8)    # y[i] = sum
        incq    %rsi
        jmp     .Lrow

.Ldone:
        popq    %rbx
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
