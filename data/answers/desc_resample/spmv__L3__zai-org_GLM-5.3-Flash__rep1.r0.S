# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix - dense vector product.
# y[i] = sum_{j=rowptr[i]..rowptr[i+1]-1} val[j] * x[col[j]]
#
# System V AMD64 ABI:
#   %rdi = nrows, %rsi = ncols (unused), %rdx = rowptr, %rcx = col,
#   %r8  = val,   %r9 = x,          stack arg = y
#
# Register assignment inside the routine:
#   %rbx = rowptr      (callee-saved)
#   %r13 = nrows       (callee-saved)
#   %r14 = row index i (callee-saved)
#   %r15 = y write pointer (callee-saved)
#   %rcx = col, %r8 = val, %r9 = x (no calls are made, so caller-saved
#          registers are safe to keep live across the loops)
#   %rax = running nonzero index j, %rdx = end of current row
#   %ymm0 = row accumulator, %ymm2 %ymm3 %ymm4 %ymm5 = temporaries

    .text
    .globl spmv
    .type  spmv, @function
spmv:
    push %rbx
    push %r13
    push %r14
    push %r15

    mov    %rdi, %r13            # nrows
    mov    %rdx, %rbx            # rowptr
    mov    40(%rsp), %r15        # y  (4 pushes * 8 + 8 return address)
    xor    %r14, %r14            # i = 0

.Lrow_loop:
    # start of row i nonzeros
    mov    (%rbx,%r14,8), %rax       # j     = rowptr[i]
    mov    8(%rbx,%r14,8), %rdx      # limit = rowptr[i+1]

    # accumulator = 0
    vxorps %ymm0, %ymm0, %ymm0

.Lvec_loop:
    # process 4 nonzeros at a time while (limit - j) >= 4
    mov    %rdx, %rsi
    sub    %rax, %rsi
    cmp    $4, %rsi
    jl     .Ltail

    vmovupd (%r8,%rax,8), %ymm2        # v = val[j..j+3]

    # gather x[col[j+k]] for k = 0..3 (indices are 64-bit longs)
    mov    (%rcx,%rax,8), %rsi        # c0
    mov    8(%rcx,%rax,8), %rdi       # c1
    vmovsd (%r9,%rsi,8), %xmm3        # x[c0] in lane 0
    vmovsd (%r9,%rdi,8), %xmm4        # x[c1] in lane 0
    vmovlhps %xmm4, %xmm3, %xmm3      # xmm3 = {x[c0], x[c1]}
    mov    16(%rcx,%rax,8), %rsi      # c2
    mov    24(%rcx,%rax,8), %rdi      # c3
    vmovsd (%r9,%rsi,8), %xmm4        # x[c2] in lane 0
    vmovsd (%r9,%rdi,8), %xmm5        # x[c3] in lane 0
    vmovlhps %xmm5, %xmm4, %xmm4      # xmm4 = {x[c2], x[c3]}
    vinsertf128 $1, %xmm4, %ymm3, %ymm3   # ymm3 = {x[c0..c3]}

    vmulpd  %ymm3, %ymm2, %ymm2       # v *= x
    vaddpd  %ymm2, %ymm0, %ymm0       # acc += v

    add    $4, %rax
    jmp    .Lvec_loop

.Ltail:
    # scalar remainder (0..3 elements)
    cmp    %rdx, %rax
    jge    .Lstore
    mov    (%rcx,%rax,8), %rsi        # c = col[j]
    vmovsd (%r8,%rax,8), %xmm2        # v = val[j]
    vmulsd (%r9,%rsi,8), %xmm2, %xmm2 # v *= x[c]
    vaddsd %xmm2, %xmm0, %xmm0        # acc += v
    inc    %rax
    jmp    .Ltail

.Lstore:
    # horizontal reduction of the 4 accumulator lanes
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = {a2, a3}
    vaddpd  %xmm1, %xmm0, %xmm0       # xmm0 = {a0+a2, a1+a3}
    vhaddpd %xmm0, %xmm0, %xmm0       # lane0 = total sum

    vmovsd  %xmm0, (%r15)             # y[i] = acc
    add     $8, %r15
    inc     %r14
    cmp     %r13, %r14
    jl      .Lrow_loop

    pop %r15
    pop %r14
    pop %r13
    pop %rbx
    ret

    .size spmv, .-spmv
