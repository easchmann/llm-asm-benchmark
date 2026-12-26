/* spmv: y = A*x, A in CSR format
 *
 * void spmv(long nrows,          %rdi
 *           long ncols,          %rsi   (unused except as doc)
 *           const long *rowptr,  %rdx
 *           const long *col,     %rcx
 *           const double *val,   %r8
 *           const double *x,     %r9
 *           double *y)           16(%rsp) after push
 *
 * Uses AVX2 vgatherqpd to fetch x[col[k]] four at a time, the row's
 * nonzeros are consumed 8 per iteration with two independent vector
 * accumulators (to hide the vaddpd latency), then 4, then a scalar tail.
 */

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        pushq   %rbx
        movq    16(%rsp), %r10          /* y */

        testq   %rdi, %rdi
        jle     .Ldone

        xorq    %r11, %r11              /* i = 0 */
        movq    (%rdx), %rax            /* k = rowptr[0] */

        .p2align 4
.Lrow:
        movq    8(%rdx,%r11,8), %rbx    /* end = rowptr[i+1] */

        vxorpd  %xmm0, %xmm0, %xmm0     /* vector acc 0 */
        vxorpd  %xmm1, %xmm1, %xmm1     /* vector acc 1 */
        vxorpd  %xmm6, %xmm6, %xmm6     /* scalar acc   */

        movq    %rbx, %rsi
        subq    $8, %rsi                /* limit = end - 8 */
        cmpq    %rsi, %rax
        jg      .Lv4

        .p2align 4
.Lv8:
        vpcmpeqd %ymm7, %ymm7, %ymm7            /* all-ones gather mask */
        vmovdqu (%rcx,%rax,8), %ymm2            /* col[k..k+3]  */
        vgatherqpd %ymm7, (%r9,%ymm2,8), %ymm4  /* x[col[k..k+3]] */

        vpcmpeqd %ymm7, %ymm7, %ymm7
        vmovdqu 32(%rcx,%rax,8), %ymm3          /* col[k+4..k+7] */
        vgatherqpd %ymm7, (%r9,%ymm3,8), %ymm5  /* x[col[k+4..k+7]] */

        vmulpd  (%r8,%rax,8), %ymm4, %ymm4      /* * val[k..k+3]  */
        vmulpd  32(%r8,%rax,8), %ymm5, %ymm5    /* * val[k+4..k+7]*/
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1

        addq    $8, %rax
        cmpq    %rsi, %rax
        jle     .Lv8

.Lv4:
        addq    $4, %rsi                        /* limit = end - 4 */
        cmpq    %rsi, %rax
        jg      .Lsc_chk

        vpcmpeqd %ymm7, %ymm7, %ymm7
        vmovdqu (%rcx,%rax,8), %ymm2
        vgatherqpd %ymm7, (%r9,%ymm2,8), %ymm4
        vmulpd  (%r8,%rax,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $4, %rax

.Lsc_chk:
        cmpq    %rbx, %rax
        jge     .Lred

        .p2align 4
.Lsc:
        movq    (%rcx,%rax,8), %rsi             /* j = col[k] */
        vmovsd  (%r9,%rsi,8), %xmm4             /* x[j] */
        vmulsd  (%r8,%rax,8), %xmm4, %xmm4      /* * val[k] */
        vaddsd  %xmm4, %xmm6, %xmm6
        incq    %rax
        cmpq    %rbx, %rax
        jl      .Lsc

.Lred:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm6, %xmm0, %xmm0
        vmovsd  %xmm0, (%r10,%r11,8)            /* y[i] = s */

        incq    %r11
        cmpq    %rdi, %r11
        jl      .Lrow

.Ldone:
        vzeroupper
        popq    %rbx
        ret

        .size   spmv, .-spmv
        .section .note.GNU-stack,"",@progbits
