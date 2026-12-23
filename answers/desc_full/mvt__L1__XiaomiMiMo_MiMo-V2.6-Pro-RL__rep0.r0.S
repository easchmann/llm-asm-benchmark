/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 * Computes:
 *   x1[i] += sum_j A[i][j] * y_1[j]        (row wise dot products)
 *   x2[i] += sum_j A[j][i] * y_2[j]        (column wise dot products)
 *
 * A is n x n, row major, element (i,j) = A[i*n + j].
 *
 * System V AMD64:  n=%rdi, x1=%rsi, x2=%rdx, y_1=%rcx, y_2=%r8, A=%r9
 *
 * Uses SSE2/AVX (256 bit, no AVX-512).  Leaf function: no calls made.
 */

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* n                        */
        movq    %rsi, %r13              /* x1                       */
        movq    %r9,  %r14              /* A                        */
        movq    %rcx, %r15              /* y_1                      */
        movq    %rdx, %rbx              /* x2                       */
        movq    %r8,  %rbp              /* y_2                      */

        /* -------------------------------------------------------------- *
         *  x1[i] += sum_j A[i][j] * y_1[j]   (both operands contiguous)
         * -------------------------------------------------------------- */
        xorl    %eax, %eax              /* i = 0                    */
        movq    %r14, %rdx              /* walk pointer to A[i][0]  */
.Lrows:
        cmpq    %r12, %rax
        jge     .Lrows_done

        movq    %rdx, %r10              /* scans the row of A       */
        movq    %r15, %r11              /* scans y_1                */

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %xmm6, %xmm6, %xmm6     /* scalar remainder acc     */

        movq    %r12, %r8
        shrq    $3, %r8                 /* n / 8 blocks of 8        */
        je      .Ldot_tail

        .p2align 4
.Ldot8:
        vmovupd (%r10), %ymm1
        vmovupd 32(%r10), %ymm2
        vmovupd (%r11), %ymm3
        vmovupd 32(%r11), %ymm5
        vmulpd  %ymm3, %ymm1, %ymm1
        vmulpd  %ymm5, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm4, %ymm4
        addq    $64, %r10
        addq    $64, %r11
        decq    %r8
        jnz     .Ldot8

.Ldot_tail:
        movq    %r12, %r8
        andq    $7, %r8                 /* n % 8 remaining          */
        je      .Ldot_reduce
.Ldot1:
        vmovsd  (%r10), %xmm1
        vmovsd  (%r11), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm6, %xmm6
        addq    $8, %r10
        addq    $8, %r11
        decq    %r8
        jnz     .Ldot1

.Ldot_reduce:
        vaddpd  %ymm4, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0
        vaddsd  %xmm6, %xmm0, %xmm0     /* full dot product         */
        leaq    (%r13,%rax,8), %r10
        vaddsd  (%r10), %xmm0, %xmm1
        vmovsd  %xmm1, (%r10)           /* x1[i] += sum             */

        leaq    (%rdx,%r12,8), %rdx     /* next row of A            */
        incq    %rax
        jmp     .Lrows

.Lrows_done:

        /* -------------------------------------------------------------- *
         *  x2[i] += sum_j A[j][i] * y_2[j]
         *
         *  Columns are processed in groups of 8.  For a fixed group
         *  i..i+7 the row j contributes the 8 contiguous elements
         *  A[j*n + i .. j*n + i+7], split into two vectors whose lanes
         *  are the partial sums of the 8 output columns; the scalar
         *  y_2[j] is broadcast and multiplied.
         * -------------------------------------------------------------- */
        movq    %r12, %r8
        andq    $-8, %r8                /* (n & ~7)                 */
        xorl    %eax, %eax              /* i = 0                    */

        .p2align 4
.Lcol8:
        cmpq    %r8, %rax
        jge     .Lcol_scalar

        leaq    (%r14,%rax,8), %rdx     /* &A[0][i]                 */
        movq    %rbp, %rsi              /* y_2                      */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm4, %ymm4, %ymm4
        movq    %r12, %rcx              /* row counter              */

        .p2align 4
.Lcol8_inner:
        vmovupd (%rdx), %ymm1
        vmovupd 32(%rdx), %ymm2
        vbroadcastsd (%rsi), %ymm3
        vmulpd  %ymm3, %ymm1, %ymm1
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm4, %ymm4
        addq    $8, %rsi
        leaq    (%rdx,%r12,8), %rdx     /* next row, same columns   */
        decq    %rcx
        jnz     .Lcol8_inner

        leaq    (%rbx,%rax,8), %r10
        vmovupd (%r10), %ymm1
        vmovupd 32(%r10), %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm4, %ymm4
        vmovupd %ymm0, (%r10)           /* x2[i .. i+3] += sum      */
        vmovupd %ymm4, 32(%r10)         /* x2[i+4 .. i+7] += sum    */
        addq    $8, %rax
        jmp     .Lcol8

        /* remaining 0..7 columns, one at a time (strided) */
.Lcol_scalar:
        cmpq    %r12, %rax
        jge     .Ldone

        leaq    (%r14,%rax,8), %rdx     /* &A[0][i]                 */
        movq    %rbp, %rsi              /* y_2                      */
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r12, %rcx
.Lcol_scalar_inner:
        vmovsd  (%rdx), %xmm1
        vmulsd  (%rsi), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rsi
        leaq    (%rdx,%r12,8), %rdx
        decq    %rcx
        jnz     .Lcol_scalar_inner

        leaq    (%rbx,%rax,8), %r10
        vaddsd  (%r10), %xmm0, %xmm1
        vmovsd  %xmm1, (%r10)           /* x2[i] += sum             */
        incq    %rax
        jmp     .Lcol_scalar

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
