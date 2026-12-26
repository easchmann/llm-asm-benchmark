/* call-id: 884069 */
/* CSR sparse matrix-vector multiply: y = A*x
 *
 *   void spmv(long nrows, long ncols, const long *rowptr,
 *             const long *col, const double *val,
 *             const double *x, double *y)
 *
 * System V AMD64 argument mapping:
 *   rdi = nrows
 *   rsi = ncols            (unused -> scratch)
 *   rdx = rowptr
 *   rcx = col
 *   r8  = val
 *   r9  = x
 *   8(%rsp) = y            (16(%rsp) after one push)
 *
 * Strategy: for every row, accumulate the dot product of the row's
 * nonzeros with x.  The x[] lookups are done with AVX2 qword-index
 * gathers (vgatherqpd), 8 nonzeros per iteration with two independent
 * accumulators, then 4, then a scalar tail.
 */

        .text
        .globl  spmv
        .type   spmv,@function
spmv:
        pushq   %rbx
        movq    16(%rsp), %r11          /* y */

        testq   %rdi, %rdi
        jle     .Ldone

        xorl    %r10d, %r10d            /* i = 0 */
        vpcmpeqd %ymm15, %ymm15, %ymm15 /* all-ones gather mask template */

        .p2align 4
.Lrow:
        movq    (%rdx,%r10,8), %rax     /* k   = rowptr[i]   */
        movq    8(%rdx,%r10,8), %rsi    /* end = rowptr[i+1] */

        vxorpd  %xmm0, %xmm0, %xmm0     /* acc0 = 0 */
        vxorpd  %xmm1, %xmm1, %xmm1     /* acc1 = 0 */

        movq    %rsi, %rbx
        subq    $8, %rbx                /* bound = end - 8 */
        cmpq    %rbx, %rax
        jg      .Lv4check

        .p2align 4
.Lv8:
        vmovdqu (%rcx,%rax,8), %ymm2            /* col[k..k+3]   */
        vmovdqu 32(%rcx,%rax,8), %ymm3          /* col[k+4..k+7] */
        vmovapd %ymm15, %ymm6
        vmovapd %ymm15, %ymm7
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vgatherqpd %ymm6, (%r9,%ymm2,8), %ymm4  /* x[col[..]] */
        vgatherqpd %ymm7, (%r9,%ymm3,8), %ymm5
        vmulpd  (%r8,%rax,8), %ymm4, %ymm4      /* * val[..]  */
        vmulpd  32(%r8,%rax,8), %ymm5, %ymm5
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    $8, %rax
        cmpq    %rbx, %rax
        jle     .Lv8

.Lv4check:
        addq    $4, %rbx                /* bound = end - 4 */
        cmpq    %rbx, %rax
        jg      .Lhsum

        vmovdqu (%rcx,%rax,8), %ymm2
        vmovapd %ymm15, %ymm6
        vxorpd  %ymm4, %ymm4, %ymm4
        vgatherqpd %ymm6, (%r9,%ymm2,8), %ymm4
        vmulpd  (%r8,%rax,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $4, %rax

.Lhsum:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        cmpq    %rsi, %rax
        jge     .Lstore

        .p2align 4
.Ltail:
        movq    (%rcx,%rax,8), %rbx     /* j = col[k] */
        vmovsd  (%r9,%rbx,8), %xmm2     /* x[j]       */
        vmulsd  (%r8,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $1, %rax
        cmpq    %rsi, %rax
        jl      .Ltail

.Lstore:
        vmovsd  %xmm0, (%r11,%r10,8)    /* y[i] = sum */
        addq    $1, %r10
        cmpq    %rdi, %r10
        jl      .Lrow

.Ldone:
        vzeroupper
        popq    %rbx
        ret

        .size   spmv, .-spmv
        .section .note.GNU-stack,"",@progbits
