/* call-id: 721327 */
/* void spmv(long nrows, long ncols, const long *rowptr, const long *col,
             const double *val, const double *x, double *y)            */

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

        movq    56(%rsp), %r10          /* y  (ret addr + 6 saved regs) */

        /* rdi = nrows, rdx = rowptr, rcx = col, r8 = val, r9 = x, r10 = y */

        testq   %rdi, %rdi
        jle     .Ldone

        xorq    %rax, %rax              /* i = 0            */
        movq    (%rdx), %r11            /* start = rowptr[0] */

.Lrow:
        movq    8(%rdx,%rax,8), %rbx    /* end = rowptr[i+1] */
        movq    %r11, %rsi              /* j = start         */
        vxorpd  %xmm0, %xmm0, %xmm0     /* scalar accumulator */

        /* ---- 8 nonzeros per iteration ---- */
        movq    %rbx, %r14
        subq    $7, %r14                /* loop while j < end-7 */
        cmpq    %r14, %rsi
        jge     .Ltail4

        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        .p2align 4
.Lloop8:
        vmovdqu (%rcx,%rsi,8), %ymm3            /* 4 column indices  */
        vmovdqu 32(%rcx,%rsi,8), %ymm4          /* next 4 indices    */
        vpcmpeqd %ymm5, %ymm5, %ymm5            /* all-ones mask     */
        vgatherqpd %ymm5, (%r9,%ymm3,8), %ymm6  /* x[col[j..j+3]]    */
        vpcmpeqd %ymm5, %ymm5, %ymm5
        vgatherqpd %ymm5, (%r9,%ymm4,8), %ymm7  /* x[col[j+4..j+7]]  */
        vmulpd  (%r8,%rsi,8), %ymm6, %ymm6
        vmulpd  32(%r8,%rsi,8), %ymm7, %ymm7
        vaddpd  %ymm6, %ymm1, %ymm1
        vaddpd  %ymm7, %ymm2, %ymm2
        addq    $8, %rsi
        cmpq    %r14, %rsi
        jl      .Lloop8

        vaddpd  %ymm2, %ymm1, %ymm1
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm0

        /* ---- one 4-wide block ---- */
.Ltail4:
        movq    %rbx, %r15
        subq    $3, %r15                /* j < end-3 ? */
        cmpq    %r15, %rsi
        jge     .Ltail1

        vmovdqu (%rcx,%rsi,8), %ymm3
        vpcmpeqd %ymm5, %ymm5, %ymm5
        vgatherqpd %ymm5, (%r9,%ymm3,8), %ymm6
        vmulpd  (%r8,%rsi,8), %ymm6, %ymm6
        vextractf128 $1, %ymm6, %xmm7
        vaddpd  %xmm7, %xmm6, %xmm6
        vunpckhpd %xmm6, %xmm6, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm0, %xmm0
        addq    $4, %rsi

        /* ---- scalar remainder ---- */
.Ltail1:
        cmpq    %rbx, %rsi
        jge     .Lstore
        .p2align 4
.Lloop1:
        movq    (%rcx,%rsi,8), %r13
        vmovsd  (%r8,%rsi,8), %xmm1
        vmulsd  (%r9,%r13,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rsi
        cmpq    %rbx, %rsi
        jl      .Lloop1

.Lstore:
        vmovsd  %xmm0, (%r10,%rax,8)
        movq    %rbx, %r11              /* next row's start = this end */
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Lrow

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
