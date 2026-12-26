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
 *   y is on the stack (7th integer arg)
 */

    .text
    .globl spmv
    .type spmv,@function

spmv:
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

    movq    (%r12,%rbx,8), %r9       /* j = rowptr[i] */
    movq    8(%r12,%rbx,8), %r10     /* end = rowptr[i+1] */

    vxorpd  %ymm1, %ymm1, %ymm1      /* vector accumulator */
    vxorpd  %xmm0, %xmm0, %xmm0      /* scalar accumulator */

    movq    %r10, %rax
    subq    %r9, %rax                /* rax = nnz in row */
    andq    $-4, %rax                /* rounded down to multiple of 4 */
    movq    %r9, %rdx
    addq    %rax, %rdx               /* rdx = vector-loop end index */

.Lvec_loop:
    cmpq    %rdx, %r9
    jge     .Lvec_done

    /* load 4 column indices */
    movq    (%r13,%r9,8), %rax
    movq    8(%r13,%r9,8), %rcx
    movq    16(%r13,%r9,8), %r8
    movq    24(%r13,%r9,8), %rsi

    /* gather x values manually into separate xmm regs */
    vmovsd  (%r15,%rax,8), %xmm2
    vmovsd  (%r15,%rcx,8), %xmm3
    vmovsd  (%r15,%r8,8), %xmm4
    vmovsd  (%r15,%rsi,8), %xmm5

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
    vaddpd  %xmm2, %xmm1, %xmm1       /* xmm1 = sum of two 128 halves */
    vhaddpd %xmm1, %xmm1, %xmm1       /* xmm1[0] = sum of both lanes */
    vmovapd %xmm1, %xmm0              /* xmm0 = partial sum */

.Lscalar_loop:
    cmpq    %r10, %r9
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
