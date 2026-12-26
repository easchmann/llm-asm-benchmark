    .text
    .globl spmv
    .type spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Arguments (SysV AMD64):
#   rdi = nrows
#   rsi = ncols        (not needed for the computation itself)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   y   = 7th argument, passed on the stack

spmv:
    push    %rbx                # callee-saved, used as scratch for column index

    # After the push, the stack layout relative to %rsp is:
    #   [rsp+0]  = saved rbx
    #   [rsp+8]  = return address
    #   [rsp+16] = y  (7th integer argument)
    mov     16(%rsp), %r11      # r11 = y pointer

    xor     %r10, %r10          # r10 = i = 0

.Lrowloop:
    cmp     %r10, %rdi          # rdi - r10
    jle     .Ldone              # if nrows <= i, done

    mov     (%rdx,%r10,8), %rax     # rax = k = rowptr[i]
    mov     8(%rdx,%r10,8), %rsi    # rsi = end = rowptr[i+1]

    xorpd   %xmm0, %xmm0            # accumulator = 0.0

.Lnzloop:
    cmp     %rax, %rsi               # rsi - rax
    jle     .Lrowend                 # if end <= k, row finished

    mov     (%rcx,%rax,8), %rbx      # rbx = col[k]
    movsd   (%r8,%rax,8), %xmm1      # xmm1 = val[k]
    movsd   (%r9,%rbx,8), %xmm2      # xmm2 = x[col[k]]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %rax
    jmp     .Lnzloop

.Lrowend:
    movsd   %xmm0, (%r11,%r10,8)     # y[i] = accumulator

    inc     %r10
    jmp     .Lrowloop

.Ldone:
    pop     %rbx
    ret

    .size spmv, .-spmv
