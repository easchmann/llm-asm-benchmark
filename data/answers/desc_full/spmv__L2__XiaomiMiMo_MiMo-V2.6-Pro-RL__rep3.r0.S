/*
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 *   y = M * x  for a sparse matrix M in CSR format.
 *
 * System V AMD64 ABI:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,     8(%rsp) on entry = y   (7th argument)
 *
 * Uses AVX encodings only (SSE2/AVX class instructions), no external calls.
 */

        .text
        .globl  spmv
        .type   spmv, @function
        .p2align 4
spmv:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* keep the array bases in callee-saved registers */
        movq    %rdx, %r12              /* rowptr                    */
        movq    %rcx, %r13              /* col                       */
        movq    %r8,  %r14              /* val                       */
        movq    %r9,  %r15              /* x                         */
        movq    48(%rsp), %rbx          /* y  (7th argument)         */

        vxorpd  %xmm15, %xmm15, %xmm15  /* +0.0, used for empty rows */

        .p2align 4
.Lrow_loop:
        movq    (%r12), %r10            /* start = rowptr[i]         */
        movq    8(%r12), %r11           /* end   = rowptr[i+1]       */
        addq    $8, %r12                /* next row reads pair i+1   */
        subq    %r10, %r11              /* n = end - start           */
        jle     .Lrow_empty

        /* accumulators:
         *   xmm0 = {sum0, sum1}   (sums of element positions 0,1 mod 4)
         *   xmm1 = {sum2, sum3}   (sums of element positions 2,3 mod 4)
         *   xmm2 = scalar sum of the remaining < 4 elements
         */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2

        leaq    (%r14,%r10,8), %r8      /* &val[start]               */
        leaq    (%r13,%r10,8), %r9      /* &col[start]               */

        movq    %r11, %rcx
        andq    $3, %r11                /* tail count, 0..3          */
        shrq    $2, %rcx                /* number of 4-element blocks */
        je      .Ltail_check

        /* main loop: 4 nonzeros per iteration
         *   loads: 4 column indices, 4 x entries, 4 values (one 32-byte load)
         *   arithmetic: two packed multiply / packed add pairs
         */
        .p2align 4
.Lunrolled:
        movq    (%r9), %rax             /* col[k+0]                  */
        movq    8(%r9), %rdx            /* col[k+1]                  */
        movq    16(%r9), %rsi           /* col[k+2]                  */
        movq    24(%r9), %r10           /* col[k+3]                  */

        vmovsd  (%r15,%rax,8), %xmm3    /* x[c0]                     */
        vmovhpd (%r15,%rdx,8), %xmm3, %xmm3     /* {x[c0], x[c1]}    */
        vmovsd  (%r15,%rsi,8), %xmm4    /* x[c2]                     */
        vmovhpd (%r15,%r10,8), %xmm4, %xmm4     /* {x[c2], x[c3]}    */

        vmovupd (%r8), %ymm5            /* val[k .. k+3]             */
        vextractf128 $1, %ymm5, %xmm6   /* {val[k+2], val[k+3]}      */

        vmulpd  %xmm5, %xmm3, %xmm3     /* two products              */
        vmulpd  %xmm6, %xmm4, %xmm4     /* two products              */
        vaddpd  %xmm3, %xmm0, %xmm0
        vaddpd  %xmm4, %xmm1, %xmm1

        addq    $32, %r8
        addq    $32, %r9
        subq    $1, %rcx
        jg      .Lunrolled

.Ltail_check:
        testq   %r11, %r11
        je      .Lrow_finish

        /* scalar tail: 1..3 remaining nonzeros (or the whole row if n < 4) */
        .p2align 4
.Ltail:
        movq    (%r9), %rax             /* col[k]                    */
        vmovsd  (%r8), %xmm5            /* val[k]                    */
        vmovsd  (%r15,%rax,8), %xmm3    /* x[col[k]]                 */
        vmulsd  %xmm5, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $8, %r8
        addq    $8, %r9
        subq    $1, %r11
        jg      .Ltail

.Lrow_finish:
        vaddpd  %xmm1, %xmm0, %xmm0     /* {s0+s2, s1+s3}            */
        vhaddpd %xmm0, %xmm0, %xmm0     /* both lanes = total sum    */
        vaddsd  %xmm2, %xmm0, %xmm0     /* plus tail sum             */
        vmovsd  %xmm0, (%rbx)           /* y[i] = ...                */
.Lnext_row:
        addq    $8, %rbx
        subq    $1, %rdi
        jg      .Lrow_loop

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .p2align 4
.Lrow_empty:
        vmovsd  %xmm15, (%rbx)          /* y[i] = 0.0                */
        jmp     .Lnext_row

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
