/*  void spmv(long nrows, long ncols, const long *rowptr, const long *col,
            const double *val, const double *x, double *y)
 *
 *  y = M *x , M given in CSR format.  AVX2 (vgatherqpd used for the indirect
 *  accesses x[col[k]]), System V AMD64 ABI, GNU as / AT&T syntax.
 *
 *  Register map after the prologue
 *    r13 = &rowptr[nrows]   (row loop limit)
 *    rdx = &rowptr[i]       (running row pointer)
 *    rcx = col base,  r8 = val base,  r9 = x base,  r15 = &y[i]
 *    rax = k (nonzero index), rbx = k_end = rowptr[i+1]
 *    ymm1 = all-ones gather mask (kept for the whole function)
 *    ymm0 = acc0, ymm4 = acc1 (2x4 double partial sums), xmm7 = scalar tail sum
 *
 *  Note: the *gather destination* ymm2 is a scratch register, never the
 *  accumulator, because vgatherqpd overwrites the whole destination.
 */

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        pushq   %rbx
        pushq   %r13
        pushq   %r15

        movq    32(%rsp), %r15              /* 7th argument: y            */
        leaq    (%rdx,%rdi,8), %r13         /* r13 = &rowptr[nrows]       */
        vpcmpeqd %ymm1, %ymm1, %ymm1        /* gather mask = all ones     */

        .p2align 4
.Lrow:
        movq    (%rdx), %rax                /* k     = rowptr[i]          */
        movq    8(%rdx), %rbx               /* k_end = rowptr[i+1]        */
        addq    $8, %rdx                    /* advance to rowptr[i+1]     */

        vxorpd  %ymm0, %ymm0, %ymm0         /* acc0 = 0                   */
        vxorpd  %ymm4, %ymm4, %ymm4         /* acc1 = 0                   */
        vxorpd  %xmm7, %xmm7, %xmm7         /* scalar tail = 0            */

        /* ---- 8 nonzeros per iteration ------------------------------- */
.Lvec8:
        leaq    8(%rax), %r10
        cmpq    %rbx, %r10
        ja      .Lvec4

        /* group 0: k .. k+3 */
        vmovdqu (%rcx,%rax,8), %ymm3        /* col[k..k+3]                */
        vgatherqpd %ymm1, (%r9,%ymm3,8), %ymm2  /* ymm2 = x[col[k..k+3]] */
        vmovupd (%r8,%rax,8), %ymm5         /* val[k..k+3]                */
        vmulpd  %ymm5, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        /* group 1: k+4 .. k+7 */
        vmovdqu 32(%rcx,%rax,8), %ymm3
        vgatherqpd %ymm1, (%r9,%ymm3,8), %ymm2
        vmovupd 32(%r8,%rax,8), %ymm5
        vmulpd  %ymm5, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4

        addq    $8, %rax
        jmp     .Lvec8

        /* ---- one possible block of 4 nonzeros ----------------------- */
.Lvec4:
        leaq    4(%rax), %r10
        cmpq    %rbx, %r10
        ja      .Lscalar

        vmovdqu (%rcx,%rax,8), %ymm3
        vgatherqpd %ymm1, (%r9,%ymm3,8), %ymm2
        vmovupd (%r8,%rax,8), %ymm5
        vmulpd  %ymm5, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %rax

        /* ---- scalar tail (0 .. 3 remaining nonzeros) ---------------- */
.Lscalar:
        cmpq    %rbx, %rax
        jae     .Lreduce

        movq    (%rcx,%rax,8), %r10         /* col[k]                     */
        vmovsd  (%r8,%rax,8), %xmm2         /* val[k]                     */
        vmulsd  (%r9,%r10,8), %xmm2, %xmm2  /* val[k] * x[col[k]]         */
        vaddsd  %xmm2, %xmm7, %xmm7
        addq    $1, %rax
        jmp     .Lscalar

        /* ---- horizontal sum, scalar tail, store y[i] ---------------- */
.Lreduce:
        vaddpd  %ymm4, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0
        vaddsd  %xmm7, %xmm0, %xmm0
        vmovsd  %xmm0, (%r15)
        addq    $8, %r15

        cmpq    %r13, %rdx                  /* all rows processed?        */
        jne     .Lrow

        vzeroupper
        popq    %r15
        popq    %r13
        popq    %rbx
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
