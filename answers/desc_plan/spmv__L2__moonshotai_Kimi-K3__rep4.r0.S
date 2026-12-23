/* spmv.S -- y = M * x, with M in CSR format.
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 ABI argument locations:
 *   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,      y passed on the stack ([rsp+8] at entry).
 *
 * Strategy: per row, AVX2 4xdouble FMA-free multiply/accumulate using
 * vgatherqpd (64-bit indices, needed because col is "long") for the
 * indirect loads x[col[k]], then a horizontal reduction, then a scalar
 * loop for the remaining 0..3 nonzeros of the row.  Every y[i] is
 * written (y is output-only), including 0.0 for empty rows.
 *
 * Register use:
 *   rbx = i (row counter)      rbp = y            r12 = k
 *   r13 = e = rowptr[i+1]      r14 = vector loop limit
 *   r15 = s = rowptr[i]        rax = scratch (column index in tail)
 *   ymm0 = accumulator         ymm1 = val/product  ymm2 = indices
 *   ymm3 = gathered x values   ymm4 = gather mask  xmm1/xmm2 = scratch
 */

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    56(%rsp), %rbp          # rbp = y (return addr + 6 pushes above rsp)

    xorl    %ebx, %ebx              # i = 0
    movq    (%rdx), %r15            # s = rowptr[0] (not assumed to be 0)
    testq   %rdi, %rdi
    jle     .Ldone

.Lrow_loop:
    movq    8(%rdx,%rbx,8), %r13    # e = rowptr[i+1]
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator = +0.0
    movq    %r15, %r12              # k = s
    movq    %r13, %r14
    subq    %r15, %r14
    andq    $-4, %r14
    addq    %r15, %r14              # limit = s + ((e - s) & -4)

.Lvec_loop:                         # while (k < limit) process 4 nonzeros
    cmpq    %r14, %r12
    jge     .Lreduce
    vmovdqu (%rcx,%r12,8), %ymm2    # col[k..k+3]
    vmovupd (%r8,%r12,8), %ymm1     # val[k..k+3]
    vpcmpeqd %ymm4, %ymm4, %ymm4    # all-ones mask (gather zeroes it)
    vgatherqpd %ymm4, (%r9,%ymm2,8), %ymm3   # x[col[k..k+3]]
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r12
    jmp     .Lvec_loop

.Lreduce:                           # horizontal sum of ymm0 -> xmm0 lane 0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm0

.Ltail_loop:                        # remaining 0..3 nonzeros, scalar
    cmpq    %r13, %r12
    jge     .Lstore
    movq    (%rcx,%r12,8), %rax     # rax = col[k]
    vmovsd  (%r9,%rax,8), %xmm1     # xmm1 = x[col[k]]
    vmulsd  (%r8,%r12,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %r12
    jmp     .Ltail_loop

.Lstore:
    vmovsd  %xmm0, (%rbp,%rbx,8)    # y[i] = dot product of row i with x
    movq    %r13, %r15              # s = e
    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
