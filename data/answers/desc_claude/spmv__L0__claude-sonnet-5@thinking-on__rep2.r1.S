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
#   [rsp+8] = y   (7th arg, passed on stack, before push)

spmv:
    push    %r12
    push    %r13

    mov     24(%rsp), %r10        # r10 = y (after two pushes, offset is 8+16=24)
    xor     %eax, %eax            # rax = i = 0

    test    %rdi, %rdi
    jle     .Ldone                # if nrows <= 0, nothing to do

.Lrowloop:
    mov     (%rdx,%rax,8), %r11   # r11 = k = rowptr[i]
    mov     8(%rdx,%rax,8), %r12  # r12 = end = rowptr[i+1]
    xorpd   %xmm0, %xmm0          # xmm0 = s = 0.0

    cmp     %r12, %r11
    jge     .Lstore                # empty row, skip inner loop

.Lkloop:
    mov     (%rcx,%r11,8), %r13   # r13 = col[k]
    movsd   (%r8,%r11,8), %xmm1   # xmm1 = val[k]
    movsd   (%r9,%r13,8), %xmm2   # xmm2 = x[col[k]]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %r11
    cmp     %r12, %r11
    jl      .Lkloop

.Lstore:
    movsd   %xmm0, (%r10,%rax,8)  # y[i] = s

    inc     %rax
    cmp     %rdi, %rax
    jl      .Lrowloop

.Ldone:
    pop     %r13
    pop     %r12
    ret

    .size spmv, .-spmv
