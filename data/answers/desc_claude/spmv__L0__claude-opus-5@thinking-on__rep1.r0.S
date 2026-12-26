/* spmv: y = A*x, A in CSR format
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 * r8 = val, r9 = x, 8(%rsp) = y   (before prologue pushes)
 *
 * Inner loop: 8 nonzeros/iteration using two AVX2 gathers (VGATHERQPD)
 * and two independent accumulators, then a 4-wide block, then a scalar tail.
 */

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    push    %rbx
    push    %rbp

    mov     24(%rsp), %r10              /* y */
    test    %rdi, %rdi
    jle     .Lret
    xor     %r11d, %r11d                /* i = 0 */

    .p2align 4
.Lrow:
    mov     (%rdx,%r11,8), %rax         /* k   = rowptr[i]   */
    mov     8(%rdx,%r11,8), %rsi        /* end = rowptr[i+1] */
    vxorpd  %xmm0, %xmm0, %xmm0         /* acc0 = 0 (zeroes full ymm0) */
    vxorpd  %xmm1, %xmm1, %xmm1         /* acc1 = 0 (zeroes full ymm1) */

    mov     %rsi, %rbx
    sub     $8, %rbx                    /* limit = end - 8 */
    cmp     %rbx, %rax
    jg      .Lrem4                      /* fewer than 8 nonzeros left */

    .p2align 4
.Lloop8:
    vmovdqu (%rcx,%rax,8), %ymm2        /* col[k   .. k+3] */
    vmovdqu 32(%rcx,%rax,8), %ymm3      /* col[k+4 .. k+7] */
    vpcmpeqd %ymm6, %ymm6, %ymm6        /* all-ones gather mask */
    vpcmpeqd %ymm7, %ymm7, %ymm7
    vgatherqpd %ymm6, (%r9,%ymm2,8), %ymm4   /* x[col[k   .. k+3]] */
    vgatherqpd %ymm7, (%r9,%ymm3,8), %ymm5   /* x[col[k+4 .. k+7]] */
    vmulpd  (%r8,%rax,8), %ymm4, %ymm4       /* * val[k   .. k+3] */
    vmulpd  32(%r8,%rax,8), %ymm5, %ymm5     /* * val[k+4 .. k+7] */
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    add     $8, %rax
    cmp     %rbx, %rax
    jle     .Lloop8

.Lrem4:
    add     $4, %rbx                    /* limit = end - 4 */
    cmp     %rbx, %rax
    jg      .Lhsum
    vmovdqu (%rcx,%rax,8), %ymm2
    vpcmpeqd %ymm6, %ymm6, %ymm6
    vgatherqpd %ymm6, (%r9,%ymm2,8), %ymm4
    vmulpd  (%r8,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $4, %rax

.Lhsum:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmp     %rsi, %rax
    jge     .Lstore
    .p2align 4
.Ltail:
    mov     (%rcx,%rax,8), %rbp         /* j = col[k] */
    vmovsd  (%r9,%rbp,8), %xmm2         /* x[j] */
    vmulsd  (%r8,%rax,8), %xmm2, %xmm2  /* * val[k] */
    vaddsd  %xmm2, %xmm0, %xmm0
    add     $1, %rax
    cmp     %rsi, %rax
    jl      .Ltail

.Lstore:
    vmovsd  %xmm0, (%r10,%r11,8)        /* y[i] = s */
    add     $1, %r11
    cmp     %rdi, %r11
    jl      .Lrow

.Lret:
    vzeroupper
    pop     %rbp
    pop     %rbx
    ret

    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
