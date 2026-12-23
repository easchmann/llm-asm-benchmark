    .text
    .globl  spmv
    .type   spmv, @function

/* void spmv(long nrows, long ncols, const long *rowptr, const long *col,
             const double *val, const double *x, double *y)
   rdi = nrows
   rsi = ncols   (unused)
   rdx = rowptr
   rcx = col
   r8  = val
   r9  = x
   [rsp+8] = y
*/

spmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    16(%rbp), %r10          /* r10 = y */

    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r11, %r11              /* r11 = i = 0 */
    movq    (%rdx), %r12            /* r12 = rowptr[0] = start of row 0 */

.Lrow_loop:
    movq    8(%rdx,%r11,8), %r13    /* r13 = rowptr[i+1] = end */
    movq    %r12, %rax              /* rax = k = start */

    /* nnz = end - start */
    movq    %r13, %rbx
    subq    %rax, %rbx
    jle     .Lrow_empty

    vxorpd  %xmm0, %xmm0, %xmm0     /* scalar accumulator */

    cmpq    $4, %rbx
    jl      .Lscalar_head

    /* vector part: process floor(nnz/4)*4 elements */
    vxorpd  %ymm1, %ymm1, %ymm1     /* vector accumulator */
    movq    %r13, %r14
    subq    %rax, %r14
    andq    $-4, %r14
    addq    %rax, %r14              /* r14 = vector end = start + (nnz & ~3) */

    .align 16
.Lvec_loop:
    /* load 4 column indices (64-bit) */
    vmovdqu (%rcx,%rax,8), %ymm2
    /* gather x[col[k]] : vpgatherqpd needs mask register in ymm */
    vpcmpeqd %xmm4, %xmm4, %xmm4
    vinsertf128 $1, %xmm4, %ymm4, %ymm4     /* all-ones mask (256-bit) */
    vxorpd  %ymm3, %ymm3, %ymm3
    vgatherqpd %ymm4, (%r9,%ymm2,8), %ymm3
    /* load 4 values */
    vmovupd (%r8,%rax,8), %ymm5
    vfmadd231pd %ymm5, %ymm3, %ymm1

    addq    $4, %rax
    cmpq    %r14, %rax
    jl      .Lvec_loop

    /* horizontal reduce ymm1 into xmm0 */
    vextractf128 $1, %ymm1, %xmm6
    vaddpd  %xmm6, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm7
    vaddsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_head:
    cmpq    %r13, %rax
    jge     .Lrow_store

    .align 16
.Lscalar_loop:
    movq    (%rcx,%rax,8), %r15     /* col[k] */
    vmovsd  (%r9,%r15,8), %xmm2     /* x[col[k]] */
    vmulsd  (%r8,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %r13, %rax
    jl      .Lscalar_loop

.Lrow_store:
    vmovsd  %xmm0, (%r10,%r11,8)
    movq    %r13, %r12              /* next row's start */
    addq    $1, %r11
    cmpq    %rdi, %r11
    jl      .Lrow_loop
    jmp     .Ldone

.Lrow_empty:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%r11,8)
    movq    %r13, %r12
    addq    $1, %r11
    cmpq    %rdi, %r11
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
