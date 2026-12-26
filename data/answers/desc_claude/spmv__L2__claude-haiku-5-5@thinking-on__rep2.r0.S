# spmv: y = M * x for an nrows x ncols matrix in CSR format.
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# SysV AMD64 arguments:
#   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,      y is the 7th argument at 8(%rsp) on entry.

        .text
        .globl  spmv
        .type   spmv, @function

spmv:
        movq    8(%rsp), %r10           # r10 = y (load before the push below)
        pushq   %rbx                    # rbx is callee-saved; it holds col index j

        xorq    %rax, %rax              # i = 0
.Lrow:
        cmpq    %rdi, %rax              # if i >= nrows, done
        jge     .Ldone

        movq    (%rdx,%rax,8), %rsi     # k   = rowptr[i]
        movq    8(%rdx,%rax,8), %r11    # end = rowptr[i+1]
        xorpd   %xmm0, %xmm0            # acc = 0.0

        cmpq    %r11, %rsi              # empty row?
        jge     .Lstore

.Lnz:
        movq    (%rcx,%rsi,8), %rbx     # j = col[k]
        movsd   (%r8,%rsi,8), %xmm1     # v = val[k]
        mulsd   (%r9,%rbx,8), %xmm1     # v *= x[j]
        addsd   %xmm1, %xmm0            # acc += v
        incq    %rsi                    # k++
        cmpq    %r11, %rsi
        jl      .Lnz

.Lstore:
        movsd   %xmm0, (%r10,%rax,8)    # y[i] = acc
        incq    %rax
        jmp     .Lrow

.Ldone:
        popq    %rbx
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
