# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#            const double *val, const double *x, double *y)
#
# Args (SysV calling convention):
#   rdi = nrows
#   rsi = ncols   (unused)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   y is the 7th argument -> passed on the stack at [rsp+8] at entry

    .text
    .globl spmv
    .type spmv, @function

spmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r14
    # after 3 pushes, return address is at rsp+24, 7th arg at rsp+32
    movq    32(%rsp), %r10         # r10 = y

    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rax, %rax            # rax = i = 0
    movq    (%rdx), %r11          # r11 = rowptr[0]

.Lrow_loop:
    movq    8(%rdx,%rax,8), %r12  # r12 = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0   # s = 0.0
    movq    %r11, %rbx            # rbx = k = rowptr[i]

.Lk_loop:
    cmpq    %r12, %rbx
    jge     .Lrow_done

    movq    (%rcx,%rbx,8), %r14      # col[k]
    vmovsd  (%r8,%rbx,8), %xmm1      # val[k]
    vmovsd  (%r9,%r14,8), %xmm2      # x[col[k]]
    vfmadd231sd %xmm2, %xmm1, %xmm0  # xmm0 += xmm1 * xmm2

    incq    %rbx
    jmp     .Lk_loop

.Lrow_done:
    vmovsd  %xmm0, (%r10,%rax,8)
    movq    %r12, %r11            # next row start = this row's end
    incq    %rax
    cmpq    %rax, %rdi
    jg      .Lrow_loop

.Ldone:
    popq    %r14
    popq    %r12
    popq    %rbx
    ret

    .size spmv, .-spmv
