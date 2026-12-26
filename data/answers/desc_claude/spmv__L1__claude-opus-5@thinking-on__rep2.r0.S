/* spmv: y = A*x  where A is in CSR format
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * rdi = nrows
 * rsi = ncols            (unused)
 * rdx = rowptr
 * rcx = col
 * r8  = val
 * r9  = x
 * 8(%rsp) on entry = y
 *
 * x86-64 System V, SSE2/AVX/AVX2 only (no AVX-512, no FMA).
 */

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        movq    32(%rsp), %r10          /* r10 = y */

        testq   %rdi, %rdi
        jle     .Ldone

        xorq    %r11, %r11              /* r11 = i = 0 */
        movq    (%rdx), %rax            /* rax = k = rowptr[0] */

/* ---------------------------------------------------------------- */
.Lrow:
        movq    8(%rdx,%r11,8), %rbx    /* rbx = end = rowptr[i+1] */

        vxorpd  %xmm0, %xmm0, %xmm0     /* scalar accumulator      */
        vxorpd  %xmm1, %xmm1, %xmm1     /* vector accumulator 0    */
        vxorpd  %xmm6, %xmm6, %xmm6     /* vector accumulator 1    */

        movq    %rbx, %r13
        subq    $7, %r13                /* while (k < end-7) do 8  */
        cmpq    %r13, %rax
        jge     .Lcheck4

        .p2align 4
.Lvec8:
        vmovdqu (%rcx,%rax,8), %ymm2            /* col[k..k+3]   */
        vmovdqu 32(%rcx,%rax,8), %ymm7          /* col[k+4..k+7] */

        vpcmpeqd %ymm3, %ymm3, %ymm3            /* all-ones mask */
        vxorpd  %ymm4, %ymm4, %ymm4
        vgatherqpd %ymm3, (%r9,%ymm2,8), %ymm4  /* x[col[k..k+3]] */

        vpcmpeqd %ymm3, %ymm3, %ymm3
        vxorpd  %ymm8, %ymm8, %ymm8
        vgatherqpd %ymm3, (%r9,%ymm7,8), %ymm8  /* x[col[k+4..]]  */

        vmulpd  (%r8,%rax,8), %ymm4, %ymm4
        vmulpd  32(%r8,%rax,8), %ymm8, %ymm8

        vaddpd  %ymm4, %ymm1, %ymm1
        vaddpd  %ymm8, %ymm6, %ymm6

        addq    $8, %rax
        cmpq    %r13, %rax
        jl      .Lvec8

.Lcheck4:
        vaddpd  %ymm6, %ymm1, %ymm1

        movq    %rbx, %r13
        subq    $3, %r13                /* at most one block of 4 left */
        cmpq    %r13, %rax
        jge     .Ltail

        vmovdqu (%rcx,%rax,8), %ymm2
        vpcmpeqd %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vgatherqpd %ymm3, (%r9,%ymm2,8), %ymm4
        vmulpd  (%r8,%rax,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    $4, %rax

.Ltail:
        cmpq    %rbx, %rax
        jge     .Lstore

        .p2align 4
.Ltailloop:
        movq    (%rcx,%rax,8), %r12     /* j = col[k]        */
        vmovsd  (%r9,%r12,8), %xmm2     /* x[j]              */
        vmulsd  (%r8,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        incq    %rax
        cmpq    %rbx, %rax
        jl      .Ltailloop

.Lstore:
        /* horizontal sum of ymm1 */
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vpermilpd $1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1

        vmovsd  %xmm1, (%r10,%r11,8)

        incq    %r11
        cmpq    %rdi, %r11
        jl      .Lrow

.Ldone:
        vzeroupper
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   spmv, .-spmv
        .section .note.GNU-stack,"",@progbits
