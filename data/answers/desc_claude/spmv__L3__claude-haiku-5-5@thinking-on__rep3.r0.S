/* spmv.S - sparse matrix-vector product y = A*x, A in CSR format.
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y);
 *
 * System V AMD64: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col,
 *                 r8=val, r9=x, 7th argument (y) at 8(%rsp) on entry.
 * Only caller-saved registers are used apart from rbx, which is saved.
 */

    .text
    .globl spmv
    .type  spmv, @function

spmv:
    pushq   %rbx                    # rbx is callee-saved; we use it as a temp
    movq    16(%rsp), %r10          # y (7th argument; shifted by the push)

    xorl    %eax, %eax              # i = 0

.Lrow:
    cmpq    %rdi, %rax              # if i >= nrows, done
    jge     .Ldone

    movq    (%rdx,%rax,8), %r11     # k   = rowptr[i]
    movq    8(%rdx,%rax,8), %rsi    # end = rowptr[i+1]  (ncols is not needed)

    xorpd   %xmm0, %xmm0            # sum = 0.0

    cmpq    %rsi, %r11              # empty row?
    jge     .Lstore

.Lnz:
    movq    (%rcx,%r11,8), %rbx     # j = col[k]
    movsd   (%r8,%r11,8), %xmm1     # v = val[k]
    mulsd   (%r9,%rbx,8), %xmm1     # v *= x[j]
    addsd   %xmm1, %xmm0            # sum += v
    incq    %r11                    # k++
    cmpq    %rsi, %r11
    jl      .Lnz

.Lstore:
    movsd   %xmm0, (%r10,%rax,8)    # y[i] = sum
    incq    %rax
    jmp     .Lrow

.Ldone:
    popq    %rbx
    ret

    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
