    .text
    .globl  spmv
    .type   spmv, @function
    .p2align 4
/* void spmv(long nrows, long ncols, const long *rowptr, const long *col,
             const double *val, const double *x, double *y)
   args: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, stack=y */
spmv:
    push    %r12
    mov     16(%rsp), %r10          /* r10 = y */
    /* build all-ones mask in ymm2 (bit 63 set in every qword lane) */
    vxorpd  %xmm2, %xmm2, %xmm2
    vcmpeqpd %ymm2, %ymm2, %ymm2    /* ymm2 = gather mask: all elements active */
    /* rdx walks rowptr[0..nrows-1] */

.Lrow:
    test    %rdi, %rdi
    je      .Ldone
    mov     (%rdx), %r11            /* k    = rowptr[i]   */
    mov     8(%rdx), %r12           /* kend = rowptr[i+1] */
    vpxor   %ymm4, %ymm4, %ymm4     /* ymm4 = accumulator s = 0 */

    /* vector part: 4 nonzeros at a time */
    .p2align 4
.Lvec:
    lea     4(%r11), %rax
    cmp     %r12, %rax
    ja      .Ltail                  /* fewer than 4 elements left */
    vmovdqu (%rcx,%r11,8), %ymm1    /* ymm1 = col[k .. k+3]  (int64 indices) */
    vgatherqpd %ymm2, (%r9,%ymm1,8), %ymm3   /* ymm3 = x[col[k .. k+3]] */
    vmulpd  (%r8,%r11,8), %ymm3, %ymm3       /* * val[k .. k+3] */
    vaddpd  %ymm3, %ymm4, %ymm4              /* s += ... */
    add     $4, %r11
    jmp     .Lvec

    /* scalar tail: 1..3 remaining nonzeros */
    .p2align 4
.Ltail:
    cmp     %r12, %r11
    jae     .Lstore
    mov     (%rcx,%r11,8), %rax     /* rax = col[k] */
    vmovsd  (%r8,%r11,8), %xmm0     /* val[k] */
    vmulsd  (%r9,%rax,8), %xmm0, %xmm0   /* * x[col[k]] */
    vaddsd  %xmm0, %xmm4, %xmm4     /* s += ... */
    inc     %r11
    jmp     .Ltail

.Lstore:
    vmovsd  %xmm4, (%r10)           /* y[i] = s */
    add     $8, %r10                /* next y element */
    add     $8, %rdx                /* next rowptr entry */
    dec     %rdi
    jmp     .Lrow

.Ldone:
    pop     %r12
    ret
    .p2align 4
    .size   spmv, .-spmv
