# spmv: CSR sparse matrix-vector product, y = A * x
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y);
#
# System V AMD64 argument registers on entry:
#   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,     7th argument y at 8(%rsp)
#
# Accumulation is sequential per row, matching the reference C loop.

        .text
        .globl  spmv
        .type   spmv, @function

spmv:
        pushq   %rbx                    # rbx is callee-saved; we use it for row end
        movq    16(%rsp), %r10          # y (return address and pushed rbx shift the stack by 16)

        xorl    %eax, %eax              # i = 0

.Lrow:
        cmpq    %rdi, %rax              # if i >= nrows, done
        jge     .Ldone

        movq    (%rdx,%rax,8), %r11     # k   = rowptr[i]
        movq    8(%rdx,%rax,8), %rbx    # end = rowptr[i+1]

        xorpd   %xmm0, %xmm0            # s = 0.0

        cmpq    %rbx, %r11              # empty row?
        jge     .Lstore

.Lnz:
        movq    (%rcx,%r11,8), %rsi     # j = col[k]
        movsd   (%r8,%r11,8), %xmm1     # v = val[k]
        mulsd   (%r9,%rsi,8), %xmm1     # v *= x[j]
        addsd   %xmm1, %xmm0            # s += v
        incq    %r11                    # ++k
        cmpq    %rbx, %r11
        jl      .Lnz

.Lstore:
        movsd   %xmm0, (%r10,%rax,8)    # y[i] = s
        incq    %rax                    # ++i
        jmp     .Lrow

.Ldone:
        popq    %rbx
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
