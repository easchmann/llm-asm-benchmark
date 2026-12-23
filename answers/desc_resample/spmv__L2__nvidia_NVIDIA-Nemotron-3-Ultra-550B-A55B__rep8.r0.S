/*  Sparse matrix-vector multiplication (CSR format) in x86-64 assembly.
 *  Computes y = M * x, where M is nrows x ncols sparse matrix.
 *  Arguments (System V AMD64 ABI):
 *    nrows   : %rdi
 *    ncols   : %rsi
 *    rowptr  : %rdx
 *    col     : %rcx
 *    val     : %r8
 *    x       : %r9
 *    y       : 8(%rsp)   (7th argument on stack)
 *
 *  Uses AVX scalar instructions (vmovsd, vmulsd, vaddsd, vxorpd).
 *  No external calls, no AVX-512.
 */

    .text
    .globl  spmv
    .type   spmv, @function
    .align  16
spmv:
    /* Save callee-saved registers we will use for row pointers */
    pushq   %r12
    pushq   %r13

    /* Load y pointer from stack (7th argument) */
    movq    24(%rsp), %r10        /* 8(%rsp) was return address, +16 for two pushes */

    /* Initialize rowptr pointer (%r11) and first start index (%r12) */
    movq    %rdx, %r11            /* %r11 = rowptr base */
    movq    (%r11), %r12          /* %r12 = rowptr[0] (start of row 0) */
    addq    $8, %r11              /* %r11 points to rowptr[1] */

    /* Row loop: %rdi = nrows (counter) */
    testq   %rdi, %rdi
    jz      .Ldone                /* nrows >= 1 per spec, but be safe */

.Lrow_loop:
    /* Load end index for current row */
    movq    (%r11), %r13          /* %r13 = rowptr[i+1] (end) */
    addq    $8, %r11              /* advance rowptr pointer for next row */

    /* Compute number of nonzeros in this row */
    movq    %r13, %rax
    subq    %r12, %rax            /* %rax = count = end - start */
    jz      .Lrow_empty           /* empty row */

    /* Initialize two accumulators */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    movq    %r12, %rsi            /* %rsi = j (nonzero index) */

    /* Process pairs of nonzeros */
.Lpair_loop:
    cmpq    $2, %rax
    jl      .Lsingle_loop

    /* First element */
    movq    (%rcx,%rsi,8), %rdx           /* %rdx = col[j] */
    vmovsd  (%r8,%rsi,8), %xmm2           /* %xmm2 = val[j] */
    vmovsd  (%r9,%rdx,8), %xmm3           /* %xmm3 = x[col[j]] */
    vmulsd  %xmm3, %xmm2, %xmm2           /* %xmm2 = val[j] * x[col[j]] */
    vaddsd  %xmm2, %xmm0, %xmm0           /* accumulate in sum0 */

    /* Second element */
    movq    8(%rcx,%rsi,8), %rdx          /* %rdx = col[j+1] */
    vmovsd  8(%r8,%rsi,8), %xmm2          /* %xmm2 = val[j+1] */
    vmovsd  (%r9,%rdx,8), %xmm3           /* %xmm3 = x[col[j+1]] */
    vmulsd  %xmm3, %xmm2, %xmm2           /* %xmm2 = val[j+1] * x[col[j+1]] */
    vaddsd  %xmm2, %xmm1, %xmm1           /* accumulate in sum1 */

    addq    $2, %rsi                      /* j += 2 */
    subq    $2, %rax                      /* count -= 2 */
    jmp     .Lpair_loop

/* Process final element if count is odd */
.Lsingle_loop:
    testq   %rax, %rax
    jz      .Lrow_done
    movq    (%rcx,%rsi,8), %rdx
    vmovsd  (%r8,%rsi,8), %xmm2
    vmovsd  (%r9,%rdx,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

/* Combine accumulators and store result */
.Lrow_done:
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)                 /* y[i] = sum */
    addq    $8, %r10                      /* advance y pointer */
    movq    %r13, %r12                    /* next start = current end */
    decq    %rdi
    jnz     .Lrow_loop
    jmp     .Ldone

/* Empty row: store zero */
.Lrow_empty:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)
    addq    $8, %r10
    movq    %r13, %r12
    decq    %rdi
    jnz     .Lrow_loop

.Ldone:
    popq    %r13
    popq    %r12
    ret

    .size   spmv, .-spmv
