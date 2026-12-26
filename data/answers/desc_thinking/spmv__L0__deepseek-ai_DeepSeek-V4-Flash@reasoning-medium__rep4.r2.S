/* spmv: Compressed sparse row matrix-vector multiply */
    .text
    .globl spmv
spmv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          /* nrows */
    movq    %rdx, %r13          /* rowptr */
    movq    %rcx, %r14          /* col */
    movq    %r8,  %r15          /* val */
    movq    %r9,  %rbx          /* x */
    movq    56(%rsp), %r10      /* y */

    xorq    %r11, %r11          /* i = 0 */

.Lrow_loop:
    cmpq    %r12, %r11
    jge     .Ldone

    movq    (%r13, %r11, 8), %rax   /* start */
    movq    8(%r13, %r11, 8), %rcx  /* end */

    movq    %rax, %rsi          /* k = start */
    cmpq    %rcx, %rsi
    jge     .Lrow_empty

    vxorpd  %ymm0, %ymm0, %ymm0 /* AVX accumulator */
    vxorpd  %xmm1, %xmm1, %xmm1 /* scalar accumulator */

.Lvector_loop:
    movq    %rcx, %rdx
    subq    %rsi, %rdx
    cmpq    $4, %rdx
    jl      .Lscalar_tail

    vmovupd (%r15, %rsi, 8), %ymm2   /* load 4 val */
    vmovdqu (%r14, %rsi, 8), %ymm3   /* load 4 col indices */
    vpcmpeqd %ymm4, %ymm4, %ymm4     /* all ones mask */
    vgatherqpd %ymm4, (%rbx, %ymm3, 8), %ymm5  /* gather x[col] */
    vmulpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm0, %ymm5, %ymm0
    addq    $4, %rsi
    jmp     .Lvector_loop

.Lscalar_tail:
    cmpq    %rcx, %rsi
    jge     .Lreduce

.Lscalar_loop:
    movq    (%r14, %rsi, 8), %rax    /* col[k] */
    vmovsd  (%r15, %rsi, 8), %xmm2   /* val[k] */
    vmovsd  (%rbx, %rax, 8), %xmm3   /* x[col[k]] */
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    incq    %rsi
    cmpq    %rcx, %rsi
    jl      .Lscalar_loop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm0, %xmm2, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10, %r11, 8)   /* y[i] = total */
    jmp     .Lnext_row

.Lrow_empty:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10, %r11, 8)   /* y[i] = 0.0 */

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
