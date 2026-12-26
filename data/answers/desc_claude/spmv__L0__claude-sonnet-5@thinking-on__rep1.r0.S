    .text
    .globl spmv
    .type spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Argument registers on entry:
#   rdi = nrows
#   rsi = ncols      (unused)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   y   = 7th arg, at [rsp+8] (no prologue pushes performed)
#
# Register usage inside the loop (all caller-saved, no need to save/restore):
#   rdi = remaining row count (decremented each outer iteration)
#   rdx = pointer walking through rowptr (rdx[0] = start, rdx[1] = end of row)
#   rcx = col base pointer (indexed)
#   r8  = val base pointer (indexed)
#   r9  = x base pointer (indexed)
#   r10 = pointer walking through y (incremented each outer iteration)
#   rax = k, current nonzero index for the row
#   rsi = end index (rowptr[i+1]) for the row
#   r11 = column index temporary
#   xmm0 = running sum s
#   xmm1 = temporary product

spmv:
    mov     8(%rsp), %r10        # r10 = y pointer (7th argument, from stack)

    test    %rdi, %rdi
    jz      .Ldone

.Louter:
    mov     (%rdx), %rax         # k = rowptr[i]
    mov     8(%rdx), %rsi        # kend = rowptr[i+1]
    xorpd   %xmm0, %xmm0         # s = 0.0

.Linner:
    cmp     %rsi, %rax
    je      .Linner_done

    mov     (%rcx,%rax,8), %r11      # colidx = col[k]
    movsd   (%r8,%rax,8), %xmm1      # xmm1 = val[k]
    mulsd   (%r9,%r11,8), %xmm1      # xmm1 = val[k] * x[colidx]
    addsd   %xmm1, %xmm0             # s += xmm1

    inc     %rax
    jmp     .Linner

.Linner_done:
    movsd   %xmm0, (%r10)        # y[i] = s

    add     $8, %rdx             # advance rowptr pointer to next row
    add     $8, %r10             # advance y pointer to next row
    dec     %rdi                 # i++ (counting down remaining rows)
    jnz     .Louter

.Ldone:
    ret

    .size spmv, .-spmv
