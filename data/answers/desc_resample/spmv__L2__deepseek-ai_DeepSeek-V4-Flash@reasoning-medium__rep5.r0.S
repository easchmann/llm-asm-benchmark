.text
.globl spmv
# void spmv(long nrows, long ncols, const long *rowptr,
#           const long *col, const double *val, const double *x,
#           double *y)
spmv:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        # 7th argument y is at offset 56 from current rsp (after 6 pushes)
        movq    56(%rsp), %r13          # y -> r13

        movq    %rdi, %r12              # nrows -> r12
        movq    %rdx, %rbx              # rowptr -> rbx
        movq    %rcx, %rbp              # col   -> rbp
        movq    %r8, %r14               # val   -> r14
        movq    %r9, %r15               # x     -> r15

        xorl    %edx, %edx              # i = 0
        testq   %r12, %r12              # if nrows == 0, skip loop
        jz      .Lend

.Louter:
        movq    (%rbx,%rdx,8), %rax     # p_start = rowptr[i]
        movq    8(%rbx,%rdx,8), %rcx    # p_end   = rowptr[i+1]
        cmpq    %rcx, %rax
        jae     .Lrow_empty             # if p_start >= p_end, zero row

        xorps   %xmm0, %xmm0            # sum = 0.0
        leaq    (%r14,%rax,8), %rsi     # val_ptr = &val[p_start]
        leaq    (%rbp,%rax,8), %rdi     # col_ptr = &col[p_start]
        leaq    (%r14,%rcx,8), %r9      # val_end = &val[p_end]

.Lrow_loop:
        cmpq    %r9, %rsi
        jae     .Lrow_done
        movq    (%rdi), %r8             # col index
        movsd   (%rsi), %xmm1           # val[k]
        movsd   (%r15,%r8,8), %xmm2     # x[col[k]]
        mulsd   %xmm2, %xmm1
        addsd   %xmm1, %xmm0
        addq    $8, %rsi
        addq    $8, %rdi
        jmp     .Lrow_loop

.Lrow_done:
        movsd   %xmm0, (%r13,%rdx,8)    # y[i] = sum
        jmp     .Lrow_next

.Lrow_empty:
        xorps   %xmm0, %xmm0
        movsd   %xmm0, (%r13,%rdx,8)    # y[i] = 0.0

.Lrow_next:
        incq    %rdx
        cmpq    %r12, %rdx
        jl      .Louter

.Lend:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
