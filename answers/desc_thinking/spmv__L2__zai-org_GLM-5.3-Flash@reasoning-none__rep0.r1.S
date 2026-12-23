# =============================================================================
#  spmv.S -- y = M * x for an nrows x ncols CSR matrix M (double precision)
#
#  void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#            const double *val, const double *x, double *y);
#
#  System V AMD64 (GNU as, AT&T syntax):
#     rdi = nrows   rsi = ncols   rdx = rowptr   rcx = col
#     r8  = val     r9  = x       y = 7th argument at 8(%rsp) on entry
#
#  For every row i:
#     y[i] = sum_{k = rowptr[i] .. rowptr[i+1]-1}  val[k] * x[col[k]]
#  Empty rows produce 0.0.  Every element of y is written exactly once,
#  sequentially (y is output only).
#
#  Implementation notes:
#    * Plain SSE2 scalar arithmetic on the low lane only: no YMM registers,
#      no gathers, no horizontal reductions, no cpuid/xgetbv dispatching.
#      This removes every dependence on fragile AVX details (VEX 128-bit
#      upper-lane behaviour, gather mask/dest operand order, vzeroupper
#      bookkeeping) that previously contaminated the per-row sums.
#    * The output pointer is loaded from 8(%rsp) before any pushes, so the
#      stack-argument offset cannot be miscounted.
#    * col[] entries are used as full 64-bit indices (type long).
#    * Runtime sizes; nrows >= 1, ncols >= 1; rows may be empty.
# =============================================================================

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        mov     8(%rsp), %rax           # y = 7th argument (read before pushes)

        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rax, %rbx              # rbx = y (walks one row per step)
        mov     %rcx, %r14              # r14 = col
        mov     %r8,  %r15              # r15 = val
        mov     %rdx, %r12              # r12 = &rowptr[i]
        lea     (%rdx,%rdi,8), %r13     # r13 = &rowptr[nrows] (end marker)
        # r9 = x (read-only for the whole routine)

.Lrow:                                  # for i in 0 .. nrows-1
        cmp     %r12, %r13
        je      .Ldone
        mov     (%r12), %rbp            # k  = rowptr[i]
        mov     8(%r12), %r10           # k1 = rowptr[i+1]
        add     $8, %r12
        pxor    %xmm0, %xmm0            # acc = 0.0 (low lane)

.Lnz:                                   # accumulate row i
        cmp     %r10, %rbp
        jge     .Lstore
        movsd   (%r15,%rbp,8), %xmm1    # val[k]
        mov     (%r14,%rbp,8), %rax     # col[k] (64-bit index)
        mulsd   (%r9,%rax,8), %xmm1     # val[k] * x[col[k]]
        addsd   %xmm1, %xmm0            # acc += ...
        inc     %rbp
        jmp     .Lnz

.Lstore:
        movsd   %xmm0, (%rbx)           # y[i] = acc
        add     $8, %rbx
        jmp     .Lrow

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   spmv, .-spmv
        .section .note.GNU-stack,"",@progbits
