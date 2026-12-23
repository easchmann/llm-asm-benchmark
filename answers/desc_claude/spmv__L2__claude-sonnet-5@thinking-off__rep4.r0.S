/* spmv.S
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * Arguments (SysV AMD64):
 *   rdi = nrows
 *   rsi = ncols   (unused in computation, but kept per signature)
 *   rdx = rowptr
 *   rcx = col
 *   r8  = val
 *   r9  = x
 *   y is on the stack at [rsp+8] after entry (7th integer arg)
 */

    .text
    .globl spmv
    .type spmv,@function

spmv:
    /* Save callee-saved registers we use */
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    /* retrieve 7th argument (y) from stack:
     * after 6 pushes (48 bytes) + return address (8 bytes) = 56 bytes offset
     */
    movq    56(%rsp), %r11      /* r11 = y */

    /* rdi = nrows, rdx = rowptr, rcx = col, r8 = val, r9 = x */
    movq    %rdi, %rbp          /* rbp = nrows */
    movq    %rdx, %r12          /* r12 = rowptr */
    movq    %rcx, %r13          /* r13 = col */
    movq    %r8,  %r14          /* r14 = val */
    movq    %r9,  %r15          /* r15 = x */
    /* r11 = y */

    xorq    %rbx, %rbx          /* rbx = row index i = 0 */

    testq   %rbp, %rbp
    jle     .Ldone

.Lrow_loop:
    cmpq    %rbp, %rbx
    jge     .Ldone

    /* load rowptr[i] and rowptr[i+1] */
    movq    (%r12,%rbx,8), %rax      /* start = rowptr[i] */
    movq    8(%r12,%rbx,8), %rdx     /* end   = rowptr[i+1] */

    vxorpd  %xmm0, %xmm0, %xmm0      /* accumulator (scalar double in low lane) */
    vxorpd  %ymm1, %ymm1, %ymm1      /* vector accumulator for 4-wide sum */

    movq    %rdx, %r10
    subq    %rax, %r10               /* r10 = nnz in row */

    movq    %rax, %r9                /* r9 = current index j */

    /* process 4 at a time using AVX2 gather-like manual load */
    movq    %r10, %rcx
    andq    $-4, %rcx                /* rcx = count rounded down to multiple of 4 */
    movq    %r9, %rdx                /* rdx = j, loop counter for vector part */
    addq    %rcx, %rdx               /* rdx = end index for vector loop */

.Lvec_loop:
    cmpq    %rdx, %r9
    jge     .Lvec_done

    /* load 4 column indices */
    movq    (%r13,%r9,8), %rax
    movq    8(%r13,%r9,8), %rcx
    movq    16(%r13,%r9,8), %r8
    movq    24(%r13,%r9,8), %rsi

    /* gather x values manually */
    vmovsd  (%r15,%rax,8), %xmm2, %xmm2
    vmovsd  (%r15,%rcx,8), %xmm3, %xmm3
    vmovsd  (%r15,%r8,8), %xmm4, %xmm4
    vmovsd  (%r15,%rsi,8), %xmm5, %xmm5

    /* pack into ymm: build [x0, x1, x2, x3] */
    vunpcklpd %xmm3, %xmm2, %xmm6     /* xmm6 = [x0, x1] */
    vunpcklpd %xmm5, %xmm4, %xmm7     /* xmm7 = [x2, x3] */
    vinsertf128 $1, %xmm7, %ymm6, %ymm6  /* ymm6 = [x0,x1,x2,x3] */

    /* load 4 val entries contiguously */
    vmovupd (%r14,%r9,8), %ymm7

    vfmadd231pd %ymm6, %ymm7, %ymm1   /* ymm1 += ymm7 * ymm6 */

    addq    $4, %r9
    jmp     .Lvec_loop

.Lvec_done:
    /* horizontal sum of ymm1 into xmm0 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1       /* xmm1 (low128) = sum of two 128 halves */
    vhaddpd %xmm1, %xmm1, %xmm1       /* xmm1[0] = sum of both lanes */
    vmovsd  %xmm1, %xmm0, %xmm0       /* xmm0 = partial sum */

    /* scalar tail: process remaining elements (r9 to rdx_total) */
    movq    %rax, %rax                /* no-op, rax reused below */
    /* recompute end = rowptr[i+1] */
    movq    8(%r12,%rbx,8), %r8       /* r8 = end */

.Lscalar_loop:
    cmpq    %r8, %r9
    jge     .Lrow_done

    movq    (%r13,%r9,8), %rax        /* col index */
    vmovsd  (%r14,%r9,8), %xmm2       /* val */
    vmovsd  (%r15,%rax,8), %xmm3      /* x[col] */
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %r9
    jmp     .Lscalar_loop

.Lrow_done:
    vmovsd  %xmm0, (%r11,%rbx,8)      /* y[i] = sum */

    incq    %rbx
    jmp     .Lrow_loop

.Ldone:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size spmv, .-spmv
