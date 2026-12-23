    .text
    .globl spmv
    .type spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Arguments (SysV AMD64):
#   rdi = nrows
#   rsi = ncols   (unused, matrix is well-formed per spec)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   y   = passed on stack at 8(%rsp) at entry

spmv:
    push    %r12                # save callee-saved register we use for col index
    mov     16(%rsp), %r10      # y pointer (8 original offset + 8 for the push)

    test    %rdi, %rdi
    jz      .Ldone

.Lrowloop:
    mov     (%rdx), %rax        # rax = rowptr[i]   (start)
    mov     8(%rdx), %r11       # r11 = rowptr[i+1] (end)
    add     $8, %rdx            # advance rowptr pointer for next row

    xorpd   %xmm0, %xmm0        # sum = 0.0

.Linner:
    cmp     %r11, %rax
    je      .Lrowdone

    mov     (%rcx,%rax,8), %r12    # col[k]
    movsd   (%r8,%rax,8), %xmm1    # val[k]
    movsd   (%r9,%r12,8), %xmm2    # x[col[k]]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %rax
    jmp     .Linner

.Lrowdone:
    movsd   %xmm0, (%r10)       # y[i] = sum
    add     $8, %r10

    dec     %rdi
    jnz     .Lrowloop

.Ldone:
    pop     %r12
    ret

    .size spmv, .-spmv
