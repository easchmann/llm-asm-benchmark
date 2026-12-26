.section .text
.globl spmv
.type spmv, @function
spmv:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12

    /* Load 7th argument (y) from stack.
     * Stack layout after pushes: [rsp] = rbx, [rsp+8] = r12, [rsp+16] = return addr, [rsp+24] = y */
    movq    24(%rsp), %r10        /* r10 = y */

    /* rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col, r8 = val, r9 = x */
    xorq    %r12, %r12            /* r12 = row index i = 0 */

.Louter_loop:
    cmpq    %rdi, %r12            /* compare i with nrows */
    jge     .Louter_done          /* if i >= nrows, exit */

    /* Load row pointers: start_k = rowptr[i], end_k = rowptr[i+1] */
    movq    (%rdx,%r12,8), %rax   /* rax = start_k (current nonzero index) */
    movq    8(%rdx,%r12,8), %rsi  /* rsi = end_k (limit for this row) */

    /* Check for empty row */
    cmpq    %rsi, %rax
    je      .Lstore_zero

    /* Initialize vector accumulator to zero */
    vxorpd  %ymm0, %ymm0, %ymm0   /* ymm0 = 4 partial sums */

    /* Vectorized loop: process 4 nonzeros per iteration */
    /* Limit index for vector loop: end_k - 4 */
    leaq    -4(%rsi), %r11        /* r11 = end_k - 4 */
    cmpq    %r11, %rax
    jg      .Lscalar_loop         /* if start_k > end_k-4, skip vector loop */

.Lvector_loop:
    /* Load 4 values from val (unaligned) */
    vmovupd (%r8,%rax,8), %ymm1   /* ymm1 = val[k..k+3] */

    /* Gather 4 x elements (AVX2 lacks 64-bit gather; emulate with scalar loads + inserts) */
    /* Zero ymm2 before building */
    vxorpd  %ymm2, %ymm2, %ymm2

    /* Pair 0: x[col[k]], x[col[k+1]] -> xmm2 = {x0, x1} */
    movq    (%rcx,%rax,8), %rbx
    vmovsd  (%r9,%rbx,8), %xmm2
    movq    8(%rcx,%rax,8), %rbx
    vmovsd  (%r9,%rbx,8), %xmm3
    vunpcklpd %xmm2, %xmm3, %xmm2     /* xmm2 = {x0, x1} */

    /* Pair 1: x[col[k+2]], x[col[k+3]] -> xmm3 = {x2, x3} */
    movq    16(%rcx,%rax,8), %rbx
    vmovsd  (%r9,%rbx,8), %xmm3
    movq    24(%rcx,%rax,8), %rbx
    vmovsd  (%r9,%rbx,8), %xmm4
    vunpcklpd %xmm3, %xmm4, %xmm3     /* xmm3 = {x2, x3} */

    /* Merge into ymm2 = {x0, x1, x2, x3} */
    vinsertf128 $0, %xmm2, %ymm2, %ymm2
    vinsertf128 $1, %xmm3, %ymm2, %ymm2

    /* Multiply-add: ymm0 += ymm1 * ymm2 */
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    /* Advance index */
    addq    $4, %rax
    cmpq    %r11, %rax
    jle     .Lvector_loop

/* Scalar remainder loop (0-3 elements) */
.Lscalar_loop:
    cmpq    %rsi, %rax
    jge     .Lhorizontal_sum

    vmovsd  (%r8,%rax,8), %xmm1           /* load val[k] */
    movq    (%rcx,%rax,8), %rbx
    vmovsd  (%r9,%rbx,8), %xmm2           /* load x[col[k]] */
    vmulsd  %xmm2, %xmm1, %xmm1           /* val * x */
    vaddsd  %xmm1, %xmm0, %xmm0           /* accumulate into low lane of ymm0 */

    incq    %rax
    jmp     .Lscalar_loop

/* Horizontal reduction of ymm0 (4 partial sums) -> scalar */
.Lhorizontal_sum:
    vextractf128 $1, %ymm0, %xmm1         /* extract high 128 bits (lanes 2,3) */
    vaddpd  %xmm1, %xmm0, %xmm0           /* add low + high -> {s0+s2, s1+s3} */
    vhaddpd %xmm0, %xmm0, %xmm0           /* horizontal add -> {total, total} */

    /* Store result to y[i] */
    vmovsd  %xmm0, (%r10,%r12,8)

    incq    %r12
    jmp     .Louter_loop

/* Handle empty row: store 0.0 */
.Lstore_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%r12,8)
    incq    %r12
    jmp     .Louter_loop

.Louter_done:
    /* Epilogue */
    popq    %r12
    popq    %rbx
    ret

.size spmv, .-spmv
