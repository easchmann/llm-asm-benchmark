# spmv: y = A * x for matrix A in CSR format.
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 arguments:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,     8(%rsp) = y (7th argument, on stack)

    .text
    .globl spmv
    .type  spmv, @function
spmv:
    # Save callee-saved registers we use.
    push %rbx
    push %r12
    # With two pushes, the 7th argument (y) is at 8 + 16 = 24(%rsp).
    mov  24(%rsp), %rbx        # rbx = y

    xor  %r10d, %r10d          # r10 = i = 0

.Lrow_loop:
    cmp  %r10, %rdi            # rdi - r10 = nrows - i
    jle  .Ldone                # if nrows <= i, we're finished
    # i < nrows: process row i.

    mov  (%rdx,%r10,8), %r11   # r11 = k = rowptr[i]
    mov  8(%rdx,%r10,8), %r12  # r12 = end = rowptr[i+1]
    vxorpd %xmm0, %xmm0, %xmm0 # s = 0.0

.Lk_loop:
    cmp  %r12, %r11            # r11 - r12 = k - end
    jge  .Lstore               # if k >= end, row is done

    mov  (%rcx,%r11,8), %rax   # rax = col[k]
    vmovsd (%r9,%rax,8), %xmm1 # xmm1 = x[col[k]]
    vmulsd (%r8,%r11,8), %xmm1, %xmm1   # xmm1 = val[k] * x[col[k]]
    vaddsd %xmm1, %xmm0, %xmm0 # s += xmm1
    add  $1, %r11
    jmp  .Lk_loop

.Lstore:
    vmovsd %xmm0, (%rbx,%r10,8)  # y[i] = s
    add  $1, %r10
    jmp  .Lrow_loop

.Ldone:
    pop  %r12
    pop  %rbx
    ret
.Lend:
    .size spmv, .Lend - spmv
```

**The bug:** In the row loop's condition, `cmp %r10, %rdi` computes `nrows - i`, and I used `jle` to branch to the row body. In AT&T syntax `jle` branches when `nrows - i <= 0` (i.e., when the loop should *exit*), so the function fell straight through to `.Ldone` on the very first iteration and never computed anything — leaving `y` untouched (undefined), which matches every row being wrong with large errors.

**The fix:** branch to the exit with `jle` and fall through into the body when `nrows - i > 0` (i.e., `i < nrows`), as shown above. The inner loop's `jge .Lstore` (exit when `k >= end`, continue when `k < end`) was already correct.
