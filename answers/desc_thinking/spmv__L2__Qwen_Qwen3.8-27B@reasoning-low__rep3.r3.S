    .text
    .globl spmv
    .type spmv, @function
    .size spmv, .-spmv

spmv:
    pushq  %rbx
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15

    /* System V AMD64 ABI:
       %rdi = nrows
       %rsi = ncols
       %rdx = rowptr
       %rcx = col
       %r8  = val
       %r9  = x
       40(%rsp) = y   (after 5 pushes)
    */

    movq   40(%rsp), %r12          /* y */
    movq   %rdx, %r13              /* rowptr */
    movq   %rcx, %r14              /* col */
    movq   %r8,  %r15              /* val */
    /* %rdi = nrows, %r9 = x */

    xorl   %eax, %eax              /* i = 0 */

.row_loop:
    movq   (%r13, %rax, 8), %r8    /* start = rowptr[i] */
    movq   8(%r13, %rax, 8), %rcx  /* end = rowptr[i+1] */

    vpxor  %ymm0, %ymm0, %ymm0     /* accumulator = 0 */
    vpxor  %xmm3, %xmm3, %xmm3     /* scalar tail accumulator = 0 */

    /* %r8 = current nnz index, %rcx = end */

.vec_loop:
    lea    4(%r8), %rbx            /* rbx = r8 + 4 */
    cmpq   %rbx, %rcx              /* end >= r8+4 ? */
    jl     .scalar_tail

    vmovdqu  0(%r14, %r8, 8), %ymm1      /* 4 x int64 column indices */
    vpsllq   $3, %ymm1, %ymm1            /* byte offsets = col * 8 */
    vgatherqpd (%r9, %ymm1), %ymm2, 0xF  /* ymm2 = x[col[0..3]] */
    vmulpd   0(%r15, %r8, 8), %ymm2, %ymm2 /* ymm2 = val * x[col] */
    vaddpd   %ymm2, %ymm0, %ymm0         /* accumulate */

    addq   $4, %r8
    jmp    .vec_loop

.scalar_tail:
    cmpq   %rcx, %r8
    je     .row_done

    movq   (%r14, %r8, 8), %rbx          /* col index */
    vmovsd (%r9, %rbx, 8), %xmm1         /* x[col] */
    vmulsd (%r15, %r8, 8), %xmm1, %xmm1  /* val * x[col] */
    vaddsd %xmm1, %xmm3, %xmm3           /* tail_acc += val * x[col] */

    incq   %r8
    jmp    .scalar_tail

.row_done:
    /* Horizontal sum of ymm0 = [a, b, c, d] (4 doubles) */
    vextractf128 $1, %ymm0, %xmm1    /* xmm1 = [c, d] */
    vaddpd   %xmm1, %xmm0, %xmm0     /* xmm0 = [a+c, b+d] */
    vpshufd  $0x01, %xmm0, %xmm1     /* xmm1 = [b+d, a+c, a+c, a+c] */
    vaddpd   %xmm1, %xmm0, %xmm0     /* xmm0 = [a+b+c+d, a+b+c+d, ...] */

    /* Add scalar tail */
    vaddsd   %xmm3, %xmm0, %xmm0     /* xmm0[0] += tail_acc */

    movsd  %xmm0, (%r12, %rax, 8)   /* y[i] = sum */

    incq   %rax
    cmpq   %rdi, %rax
    jl     .row_loop

    vzeroupper

    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    ret
