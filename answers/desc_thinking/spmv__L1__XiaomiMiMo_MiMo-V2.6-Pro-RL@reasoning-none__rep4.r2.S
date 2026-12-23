    .text
    .globl spmv
    .type spmv, @function

/*
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col,
 *           const double *val, const double *x,
 *           double *y)
 *
 * CSR SpMV:
 *   For each row i in [0, nrows):
 *     acc = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 *     y[i] = acc
 *
 * Strategy per row:
 *   - Zero ymm0 (4-lane vector accumulator) and xmm10 (scalar tail accumulator).
 *   - If the row has >= 4 nonzeros, process in 4-wide groups using AVX2
 *     vpgatherqq for the scattered x[col[k]] loads.
 *   - Any remaining (< 4) tail is done scalar into xmm10.
 *   - Horizontal sum across vector lanes plus tail -> y[i].
 */
spmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    16(%rbp), %r15          # r15 = running y pointer (y is 7th arg)

    movq    %rcx, %r13              # r13 = col base (constant)
    leaq    (%rdx, %rdi, 8), %rbx   # rbx = &rowptr[nrows] (loop bound)

.Lrow_loop:
    cmpq    %rbx, %rdx
    jae     .Lend_rows

    movq    (%rdx), %rax            # k      = rowptr[i]
    movq    8(%rdx), %r10           # k_end  = rowptr[i+1]
    addq    $8, %rdx                # advance rowptr running ptr

    vpxor   %ymm0, %ymm0, %ymm0     # vector accumulator (4 lanes)
    vxorpd  %xmm10, %xmm10, %xmm10  # scalar tail accumulator

    cmpq    %r10, %rax
    jae     .Lstore_row             # empty row -> y[i] = 0

    movq    %r10, %r14
    subq    %rax, %r14              # count = k_end - k
    cmpq    $4, %r14
    jb      .Ltail_only             # small row -> scalar-only tail

    # --- Vectorized 4-wide body ---
    movq    %r14, %rcx
    shrq    $2, %rcx                # groups = count / 4
    andq    $3, %r14                # tail   = count % 4

.Lvec_loop:
    vpcmpeqq %ymm1, %ymm1, %ymm1    # mask = all-ones (4 qwords)
    vmovdqu  (%r13, %rax, 8), %ymm3  # ymm3 = col[k..k+3]
    vpgatherqq %ymm1, (%r9, %ymm3, 8), %ymm4   # ymm4 = x[col[k..k+3]]
    vmovupd  (%r8, %rax, 8), %ymm5   # ymm5 = val[k..k+3]
    vmulpd   %ymm5, %ymm4, %ymm4
    vaddpd   %ymm4, %ymm0, %ymm0
    addq     $4, %rax
    decq     %rcx
    jnz      .Lvec_loop

.Ltail_only:
    # r14 = leftover count (0..3 via vector path; 1..3 via scalar-only path)
    testq    %r14, %r14
    jz       .Lreduce

.Ltail_loop:
    vmovsd   (%r8, %rax, 8), %xmm1
    movq     (%r13, %rax, 8), %rcx
    vmulsd   (%r9, %rcx, 8), %xmm1, %xmm1
    vaddsd   %xmm1, %xmm10, %xmm10
    addq     $1, %rax
    decq     %r14
    jnz      .Ltail_loop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd   %xmm1, %xmm0, %xmm0   # low 128: [a0+a2, a1+a3]
    vaddpd   %xmm10, %xmm0, %xmm0  #        += [tail_sum, 0]
    vhaddpd  %xmm0, %xmm0, %xmm0   # lane0 = total
    vmovsd   %xmm0, (%r15)
    addq     $8, %r15
    jmp      .Lrow_loop

.Lstore_row:
    vmovsd   %xmm10, (%r15)         # xmm10 holds 0.0
    addq     $8, %r15
    jmp      .Lrow_loop

.Lend_rows:
    vzeroupper
    popq     %r15
    popq     %r14
    popq     %r13
    popq     %rbx
    movq     %rbp, %rsp
    popq     %rbp
    ret
    .size spmv, .-spmv
