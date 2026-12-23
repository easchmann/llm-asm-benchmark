/*  void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *            const double *val, const double *x, double *y)
 *
 *  y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 *  CSR storage, x86-64 SysV ABI, GNU as / AT&T syntax, AVX2, no calls.
 *
 *  Inner loop: 8 nonzeros per vector iteration (two accumulators of 4
 *  doubles), one possible 4-wide vector block, then a scalar tail (0..3).
 *  The indirect accesses x[col[k]] use vgatherqpd (64-bit indices, i.e.
 *  the 8-byte `long` column indices).
 *
 *  AT&T operand order of the gather is %mask, (base,%index,scale), %dst.
 *  Note: vgatherqpd *clears its mask register* when it completes, so the
 *  all-ones mask must be (re-)initialised immediately before every gather.
 *
 *  Register map after prologue
 *    r13 = &rowptr[nrows] (row-loop limit), rdx = &rowptr[i]
 *    rcx = col base, r8 = val base, r9 = x base, r15 = &y[i]
 *    rax = k, rbx = k_end = rowptr[i+1]
 *    ymm0 = acc0, ymm4 = acc1, xmm7 = scalar tail sum
 *    ymm1 = gather mask (all ones), ymm2 = gather destination (scratch)
 *    ymm3 = index vector, ymm5 = value vector
 *  Callee-saved registers used: rbx, r13, r15 (saved/restored).
 *
 *  7th argument (y) is on the stack at 8(%rsp) at entry -> 32(%rsp) after
 *  the three pushes below.
 */

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        pushq   %rbx
        pushq   %r13
        pushq   %r15

        movq    32(%rsp), %r15              /* y (7th argument)          */
        leaq    (%rdx,%rdi,8), %r13         /* r13 = &rowptr[nrows]      */

        .p2align 4
.Lrow:
        movq    (%rdx), %rax                /* k     = rowptr[i]         */
        movq    8(%rdx), %rbx               /* k_end = rowptr[i+1]       */
        addq    $8, %rdx

        vxorpd  %ymm0, %ymm0, %ymm0         /* acc0 = 0                  */
        vxorpd  %ymm4, %ymm4, %ymm4         /* acc1 = 0                  */
        vxorpd  %xmm7, %xmm7, %xmm7         /* scalar tail sum = 0       */

        /* ---- 8 nonzeros per iteration ------------------------------- */
.Lvec8:
        leaq    8(%rax), %r10
        cmpq    %rbx, %r10
        ja      .Lvec4                      /* k + 8 > k_end             */

        /* k .. k+3 */
        vmovdqu (%rcx,%rax,8), %ymm3        /* col[k..k+3]               */
        vpcmpeqd %ymm1, %ymm1, %ymm1        /* mask = all ones           */
        vgatherqpd %ymm1, (%r9,%ymm3,8), %ymm2 /* ymm2 = x[col[k..k+3]] */
        vmovupd (%r8,%rax,8), %ymm5         /* val[k..k+3]               */
        vmulpd  %ymm5, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        /* k+4 .. k+7 */
        vmovdqu 32(%rcx,%rax,8), %ymm3
        vpcmpeqd %ymm1, %ymm1, %ymm1        /* mask cleared by gather!   */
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
        ja      .Lscalar                    /* k + 4 > k_end             */

        vmovdqu (%rcx,%rax,8), %ymm3
        vpcmpeqd %ymm1, %ymm1, %ymm1
        vgatherqpd %ymm1, (%r9,%ymm3,8), %ymm2
        vmovupd (%r8,%rax,8), %ymm5
        vmulpd  %ymm5, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %rax

        /* ---- scalar tail (0 .. 3 remaining nonzeros) ---------------- */
.Lscalar:
        cmpq    %rbx, %rax
        jae     .Lreduce

        movq    (%rcx,%rax,8), %r10         /* col[k]                    */
        vmovsd  (%r8,%rax,8), %xmm2         /* val[k]                    */
        vmulsd  (%r9,%r10,8), %xmm2, %xmm2  /* val[k] * x[col[k]]        */
        vaddsd  %xmm2, %xmm7, %xmm7
        addq    $1, %rax
        jmp     .Lscalar

        /* ---- horizontal sum, add tail sum, store y[i] --------------- */
.Lreduce:
        vaddpd  %ymm4, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0         /* lane0 = lane1 = total     */
        vaddsd  %xmm7, %xmm0, %xmm0
        vmovsd  %xmm0, (%r15)
        addq    $8, %r15

        cmpq    %r13, %rdx                  /* all rows processed?       */
        jne     .Lrow

        vzeroupper
        popq    %r15
        popq    %r13
        popq    %rbx
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
