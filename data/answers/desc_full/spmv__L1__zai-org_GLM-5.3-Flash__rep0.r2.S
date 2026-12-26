# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix - dense vector product:  y[i] = sum_k val[k]*x[col[k]]
# over k in [rowptr[i], rowptr[i+1]).
#
# System V ABI: rdi=nrows, rsi=ncols (unused), rdx=rowptr, rcx=col,
#               r8=val, r9=x, 8(%rsp)=y  (7th argument, first stack slot)
#
# Strategy: per row, process 4 nonzeros per iteration.  The four x values
# are gathered into a 128-bit pair with scalar moves (no gather instruction),
# multiplied against val, and accumulated into two independent partial-sum
# accumulators.  Remaining 1..3 nonzeros are handled scalar.  The partial
# sums are reduced horizontally before storing y[i].

    .text
    .globl  spmv
    .type   spmv, @function
    .p2align 4
spmv:
    movq    8(%rsp), %r10            # %r10 = y (7th argument)

.Lrow_loop:
    movq    (%rdx), %rax             # k    = rowptr[i]
    movq    8(%rdx), %r11            # end  = rowptr[i+1]
    addq    $8, %rdx                 # advance rowptr pointer
    vpxor   %xmm0, %xmm0, %xmm0      # accA = 0 (partial sums, lanes 0/1)
    vpxor   %xmm5, %xmm5, %xmm5      # accB = 0 (partial sums, lanes 0/1)

    movq    %r11, %rsi
    subq    %rax, %rsi               # remaining = end - k
    cmpq    $4, %rsi
    jb      .Ltail

.Lvec_loop:
    movq    (%rcx,%rax,8), %rsi      # c0 = col[k]
    vmovsd  (%r9,%rsi,8), %xmm1      # xmm1 = x[c0]
    movq    8(%rcx,%rax,8), %rsi     # c1 = col[k+1]
    vmovhpd (%r9,%rsi,8), %xmm1, %xmm1  # xmm1 = [x0, x1]
    movq    16(%rcx,%rax,8), %rsi    # c2 = col[k+2]
    vmovsd  (%r9,%rsi,8), %xmm2      # xmm2 = x[c2]
    movq    24(%rcx,%rax,8), %rsi    # c3 = col[k+3]
    vmovhpd (%r9,%rsi,8), %xmm2, %xmm2  # xmm2 = [x2, x3]

    vmovupd (%r8,%rax,8), %xmm3      # val[k],   val[k+1]
    vmovupd 16(%r8,%rax,8), %xmm4    # val[k+2], val[k+3]
    vmulpd  %xmm3, %xmm1, %xmm1      # [v0*x0, v1*x1]
    vmulpd  %xmm4, %xmm2, %xmm2      # [v2*x2, v3*x3]
    vaddpd  %xmm1, %xmm0, %xmm0      # accA += products
    vaddpd  %xmm2, %xmm5, %xmm5      # accB += products

    addq    $4, %rax
    movq    %r11, %rsi
    subq    %rax, %rsi               # remaining = end - k
    cmpq    $4, %rsi
    jae     .Lvec_loop

.Ltail:
    cmpq    %r11, %rax
    jae     .Lstore
.Lk_loop:
    movq    (%rcx,%rax,8), %rsi      # c = col[k]
    vmovsd  (%r9,%rsi,8), %xmm1      # x[c]
    vmovsd  (%r8,%rax,8), %xmm2      # val[k]
    vmulsd  %xmm2, %xmm1, %xmm1      # val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0      # accumulate into lane 0
    incq    %rax
    cmpq    %r11, %rax
    jb      .Lk_loop

.Lstore:
    vaddpd  %xmm5, %xmm0, %xmm0      # [a0+b0, a1+b1]
    vhaddpd %xmm0, %xmm0, %xmm1      # lane0 = total sum
    vmovsd  %xmm1, (%r10)            # y[i] = sum
    addq    $8, %r10
    decq    %rdi
    jne     .Lrow_loop

    vzeroupper
    ret
    .size   spmv, .-spmv
