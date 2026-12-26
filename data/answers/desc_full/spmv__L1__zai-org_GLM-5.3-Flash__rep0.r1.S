# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix - dense vector product:  y[i] = sum_k val[k]*x[col[k]]
# over k in [rowptr[i], rowptr[i+1]).
#
# System V ABI: rdi=nrows, rsi=ncols (unused scratch), rdx=rowptr, rcx=col,
#               r8=val, r9=x, 8(%rsp)=y
#
# Strategy: per row, accumulate 4 nonzeros at a time with AVX2 gather
# (vpgatherqq), then a scalar loop over the remaining elements, and finally
# reduce the 4 accumulator lanes horizontally before storing y[i].

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    movq    8(%rsp), %r10            # %r10 = y (7th argument, first stack slot)
    vpcmpeqq %ymm3, %ymm3, %ymm3    # %ymm3 = all-ones gather mask (set once)
    testq   %rdi, %rdi
    je      .Ldone

.Lrow_loop:
    movq    (%rdx), %rax             # k    = rowptr[i]
    movq    8(%rdx), %r11            # end  = rowptr[i+1]
    addq    $8, %rdx                 # advance rowptr pointer
    vpxor   %ymm0, %ymm0, %ymm0      # zero 4-lane accumulator

    # vector main loop: while (end - k) >= 4
    movq    %r11, %rsi
    subq    %rax, %rsi               # remaining = end - k
    cmpq    $4, %rsi
    jb      .Ltail

.Lvec_loop:
    vmovdqu (%rcx,%rax,8), %ymm1              # col[k .. k+3]
    vpgatherqq %ymm3, (%r9,%ymm1,8), %ymm2    # x[col[k] .. x[col[k+3]]]
    vmovupd (%r8,%rax,8), %ymm4               # val[k .. k+3]
    vmulpd  %ymm4, %ymm2, %ymm2               # val * x
    vaddpd  %ymm2, %ymm0, %ymm0               # accumulate
    addq    $4, %rax
    movq    %r11, %rsi
    subq    %rax, %rsi
    cmpq    $4, %rsi
    jae     .Lvec_loop

.Ltail:
    cmpq    %r11, %rax
    jae     .Lreduce
.Lk_loop:
    movq    (%rcx,%rax,8), %rsi      # col[k]
    vmovsd  (%r9,%rsi,8), %xmm1      # x[col[k]]
    vmulsd  (%r8,%rax,8), %xmm1, %xmm1   # val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0       # accumulate into lane 0
    incq    %rax
    cmpq    %r11, %rax
    jb      .Lk_loop

.Lreduce:
    # horizontal sum of the 4 accumulator lanes
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       # lane0+lane2, lane1+lane3
    vpermilpd $1, %xmm0, %xmm1        # swap halves
    vaddsd  %xmm1, %xmm0, %xmm0       # final sum in xmm0
    vmovsd  %xmm0, (%r10)             # y[i] = sum
    addq    $8, %r10
    decq    %rdi
    jne     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size   spmv, .-spmv
