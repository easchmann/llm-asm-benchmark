/* spmv: CSR sparse matrix-vector multiply */
    .text
    .globl spmv
    .type spmv, @function

spmv:
    /* save callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* move arguments to callee-saved / stable registers */
    movq    %rdi, %r12          /* nrows */
    movq    %rdx, %r13          /* rowptr */
    movq    %rcx, %r14          /* col */
    movq    %r8, %r15           /* val */
    movq    %r9, %rbx           /* x */
    movq    16(%rbp), %r10      /* y */

    xorl    %r11d, %r11d        /* i = 0 */

.Lrow_loop:
    cmpq    %r12, %r11
    jge     .Ldone

    /* start = rowptr[i], end = rowptr[i+1] */
    movq    (%r13,%r11,8), %rsi /* k = start */
    movq    8(%r13,%r11,8), %rcx /* end */
    movq    %rcx, %rdx
    subq    %rsi, %rdx          /* rdx = nnz */
    testq   %rdx, %rdx
    jz      .Lstore_zero

    /* q = nnz/4, rem = nnz%4 */
    movq    %rdx, %rdi
    andq    $3, %rdx            /* rdx = rem */
    movq    %rdi, %rax
    shrq    $2, %rax            /* rax = q */

    /* clear accumulators: ymm0 for vector sum, xmm5 for scalar tail */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm5, %xmm5, %xmm5

    testq   %rax, %rax
    jz      .Ltail

.Lvec_loop:
    /* load 4 col indices (as 4 qwords) */
    vmovupd (%r14,%rsi,8), %ymm1
    /* set all-ones mask */
    vpcmpeqd %ymm2, %ymm2, %ymm2
    /* gather x[indices] */
    vgatherqpd %ymm2, (%rbx,%ymm1,8), %ymm3
    /* load 4 values and multiply-accumulate */
    vmovupd (%r15,%rsi,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    addq    $4, %rsi
    decq    %rax
    jnz     .Lvec_loop

.Ltail:
    testq   %rdx, %rdx
    jz      .Lcombine

    /* scalar tail */
    xorl    %ecx, %ecx          /* j = 0 */
.Lscalar:
    movq    (%r14,%rsi,8), %rax /* col[k] */
    vmovsd  (%r15,%rsi,8), %xmm6
    vmovsd  (%rbx,%rax,8), %xmm7
    vmulsd  %xmm6, %xmm7, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    incq    %rsi
    incq    %rcx
    cmpq    %rdx, %rcx
    jl      .Lscalar

.Lcombine:
    /* horizontally sum the 4 lanes in ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    /* add scalar tail sum */
    vaddsd  %xmm5, %xmm0, %xmm0

    /* store y[i] */
    vmovsd  %xmm0, (%r10,%r11,8)
    jmp     .Lnext_row

.Lstore_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%r11,8)
    jmp     .Lnext_row

.Lnext_row:
    incq    %r11
    jmp     .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
