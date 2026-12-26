        .text
        .globl spmv
        .type spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#            const double *val, const double *x, double *y)
#
# Arguments (SysV AMD64 ABI):
#   rdi = nrows
#   rsi = ncols        (unused in computation, but kept intact)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   y   = 7th arg, passed on the stack at [rsp+8] at function entry

spmv:
        push    %r15
        push    %rbx
        # After the two pushes above, the original 7th stack argument (y),
        # which was at 8(%rsp) on entry, is now at 24(%rsp).
        mov     24(%rsp), %r15          # r15 = y

        xor     %rbx, %rbx              # rbx = i = 0
        mov     (%rdx), %rax            # rax = start = rowptr[0]

.Louter:
        cmp     %rdi, %rbx
        jge     .Ldone

        mov     8(%rdx,%rbx,8), %r10    # r10 = end = rowptr[i+1]
        pxor    %xmm0, %xmm0            # xmm0 = sum = 0.0

.Linner:
        cmp     %r10, %rax
        jge     .Lstore

        mov     (%rcx,%rax,8), %r11     # r11 = col[k]
        movsd   (%r8,%rax,8), %xmm1     # xmm1 = val[k]
        movsd   (%r9,%r11,8), %xmm2     # xmm2 = x[col[k]]
        mulsd   %xmm2, %xmm1
        addsd   %xmm1, %xmm0

        incq    %rax
        jmp     .Linner

.Lstore:
        movsd   %xmm0, (%r15,%rbx,8)    # y[i] = sum

        movq    %r10, %rax              # next row's start = this row's end
        incq    %rbx
        jmp     .Louter

.Ldone:
        pop     %rbx
        pop     %r15
        ret

        .size spmv, .-spmv
