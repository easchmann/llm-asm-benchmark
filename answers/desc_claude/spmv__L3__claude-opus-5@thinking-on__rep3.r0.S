    .text
    .globl  spmv
    .type   spmv, @function

/* void spmv(long nrows, long ncols, const long *rowptr, const long *col,
             const double *val, const double *x, double *y)

   rdi = nrows
   rsi = ncols            (unused)
   rdx = rowptr
   rcx = col
   r8  = val
   r9  = x
   32(%rsp) = y           (after 3 pushes)
*/
spmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    movq    32(%rsp), %r10          /* y */
    testq   %rdi, %rdi
    jle     .Ldone
    xorq    %r11, %r11              /* i = 0 */

.Lrow:
    movq    (%rdx,%r11,8), %rax     /* j   = rowptr[i]   */
    movq    8(%rdx,%r11,8), %rbx    /* end = rowptr[i+1] */

    vxorpd  %xmm0, %xmm0, %xmm0     /* scalar accumulator          */
    vxorpd  %xmm4, %xmm4, %xmm4     /* vector accumulator 0 (ymm4) */
    vxorpd  %xmm5, %xmm5, %xmm5     /* vector accumulator 1 (ymm5) */

    leaq    -7(%rbx), %r13          /* while (j < end-7) : 8 at a time */
    cmpq    %r13, %rax
    jge     .Lv4

    .p2align 4
.Lvec8:
    vmovdqu (%rcx,%rax,8), %ymm2            /* col[j .. j+3]   */
    vmovdqu 32(%rcx,%rax,8), %ymm6          /* col[j+4 .. j+7] */
    vpcmpeqd %ymm3, %ymm3, %ymm3            /* all-ones mask   */
    vgatherqpd %ymm3, (%r9,%ymm2,8), %ymm1  /* x[col[j..j+3]]  */
    vpcmpeqd %ymm3, %ymm3, %ymm3            /* mask was zeroed */
    vgatherqpd %ymm3, (%r9,%ymm6,8), %ymm7  /* x[col[j+4..7]]  */
    vmulpd  (%r8,%rax,8), %ymm1, %ymm1
    vmulpd  32(%r8,%rax,8), %ymm7, %ymm7
    vaddpd  %ymm1, %ymm4, %ymm4
    vaddpd  %ymm7, %ymm5, %ymm5
    addq    $8, %rax
    cmpq    %r13, %rax
    jl      .Lvec8

.Lv4:
    vaddpd  %ymm5, %ymm4, %ymm4

    leaq    -3(%rbx), %r13          /* while (j < end-3) : 4 at a time */
    cmpq    %r13, %rax
    jge     .Lreduce

    .p2align 4
.Lvec4:
    vmovdqu (%rcx,%rax,8), %ymm2
    vpcmpeqd %ymm3, %ymm3, %ymm3
    vgatherqpd %ymm3, (%r9,%ymm2,8), %ymm1
    vmulpd  (%r8,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    addq    $4, %rax
    cmpq    %r13, %rax
    jl      .Lvec4

.Lreduce:
    vextractf128 $1, %ymm4, %xmm1
    vaddpd  %xmm1, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm0

    cmpq    %rbx, %rax              /* scalar remainder */
    jge     .Lstore

    .p2align 4
.Ltail:
    movq    (%rcx,%rax,8), %r12
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  (%r9,%r12,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %rbx, %rax
    jl      .Ltail

.Lstore:
    vmovsd  %xmm0, (%r10,%r11,8)
    addq    $1, %r11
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
