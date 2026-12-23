/*
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col,
 *           const double *val, const double *x,
 *           double *y);
 *
 * CSR SpMV:  y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 *
 * System V calling convention:
 *   nrows -> %rdi      ncols -> %rsi      rowptr -> %rdx
 *   col   -> %rcx      val    -> %r8      x      -> %r9
 *   y     -> 8(%rsp)   (7th argument, on the stack)
 *
 * The accumulation is performed strictly in increasing k order
 * (non-fused multiply + add), exactly like the reference C loop, with a
 * single scalar accumulator per row.  Only SSE2 instructions are used,
 * so no other function or CPU feature is required.
 */

        .text
        .globl  spmv
        .type   spmv, @function

/*
 * One nonzero:  s += val[k] * x[col[k]]
 *   \off is the byte offset of the current k from %rax (unrolling).
 * Scratch: %r11 = column index, %xmm1, %xmm2.
 */
        .macro  NZ  off
        movq    \off(%rcx,%rax,8), %r11         # t = col[k]
        movsd   (%r9,%r11,8), %xmm1             # x[t]
        movsd   \off(%r8,%rax,8), %xmm2         # val[k]
        mulsd   %xmm2, %xmm1                    # val[k] * x[col[k]]
        addsd   %xmm1, %xmm0                    # s += ...
        .endm

        .align  16
spmv:
        pushq   %rbx                            # save callee-saved register
        movq    16(%rsp), %rbx                  # %rbx = y (running pointer)

        testq   %rdi, %rdi                      # nrows < 1 -> nothing to do
        jle     .Ldone

/*
 * Row loop
 *   %rdi : rows left
 *   %rdx : running pointer into rowptr (points at rowptr[i])
 *   %rbx : running pointer into y      (points at y[i])
 *   %rax : k           %rsi : rowptr[i+1]
 *   %r10 : remaining nonzeros of the row    %xmm0 : s
 */
.Lrow:
        movq    (%rdx), %rax                    # k    = rowptr[i]
        movq    8(%rdx), %rsi                   # kend = rowptr[i+1]
        addq    $8, %rdx                        # advance rowptr pointer
        xorpd   %xmm0, %xmm0                    # s = 0.0

        movq    %rsi, %r10
        subq    %rax, %r10                      # n = rowptr[i+1] - rowptr[i]
        jle     .Lstore                         # empty row: s stays 0.0

        cmpq    $4, %r10
        jl      .Ltail                          # n < 4 -> scalar tail

        /* main loop: 4 nonzeros per iteration (keeps evaluation in order) */
.Lblock:
        NZ      0
        NZ      8
        NZ      16
        NZ      24
        addq    $4, %rax
        subq    $4, %r10
        cmpq    $4, %r10
        jge     .Lblock

        /* tail: 0..3 remaining nonzeros */
.Ltail:
        testq   %r10, %r10
        jle     .Lstore
.Lelem:
        NZ      0
        addq    $1, %rax
        subq    $1, %r10
        jg      .Lelem

.Lstore:
        movsd   %xmm0, (%rbx)                   # y[i] = s
        addq    $8, %rbx                        # ++y
        subq    $1, %rdi                        # --rows left
        jnz     .Lrow

.Ldone:
        popq    %rbx
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
