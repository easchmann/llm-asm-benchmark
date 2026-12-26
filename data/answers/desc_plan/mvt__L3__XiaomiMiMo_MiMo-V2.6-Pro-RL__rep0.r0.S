/* ---------------------------------------------------------------
 * mvt(n, x1, x2, y_1, y_2, A)
 *
 *   x1[i] += sum_j A[i*n + j] * y_1[j]          (rows of A)
 *   x2[j] += sum_i A[i*n + j] * y_2[i]
 *
 * Kernel 2 is executed row-wise:
 *   for each row i:  x2[j] += y_2[i] * A[i][j]  for all j
 * which is mathematically identical and gives unit stride on A and x2.
 *
 * System V AMD64 ABI, GNU as, AT&T syntax, AVX (no AVX-512).
 * --------------------------------------------------------------- */

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        /* ----- callee-saved registers -----
         * push r15,r14,r13,r12,rbx : 5*8 = 40 bytes, rsp stays 16-aligned */
        pushq   %r15
        pushq   %r14
        pushq   %r13
        pushq   %r12
        pushq   %rbx

        /* ----- permanent homes for the arguments ----- */
        movq    %rdi, %rbx              /* rbx = n                    */
        movq    %rsi, %r12              /* r12 = x1                   */
        movq    %rcx, %r13              /* r13 = y_1                  */
        movq    %rdx, %r14              /* r14 = x2                   */
        movq    %r8,  %r15              /* r15 = y_2                  */
        /* r9 = A is left untouched until the very end                */

        /* ----- constants ----- */
        leaq    (,%rbx,8), %r11         /* r11 = 8*n  (row stride)    */
        movq    %rbx, %rdx
        andq    $-8, %rdx               /* rdx = 8*floor(n/8) elems   */

/* =================================================================
 * kernel 1:  x1 += A * y_1
 * ================================================================= */
        movq    %r9, %rcx               /* rcx = pointer to row i of A */
        xorq    %rdi, %rdi              /* i = 0                       */

.L1_row:
        vxorpd  %ymm0, %ymm0, %ymm0     /* 4 partial sums              */
        vxorpd  %ymm1, %ymm1, %ymm1     /* 4 more partial sums         */
        xorq    %r8, %r8                /* j = 0                       */

.L1_vec:
        cmpq    %rdx, %r8
        jae     .L1_vecdone             /* stop at 8*floor(n/8)        */
        vmovupd (%rcx,%r8,8),    %ymm2  /* A[i][j ... j+3]             */
        vmovupd 32(%rcx,%r8,8),  %ymm3  /* A[i][j+4 ... j+7]           */
        vmovupd (%r13,%r8,8),    %ymm4  /* y_1[j ... j+3]              */
        vmovupd 32(%r13,%r8,8),  %ymm5  /* y_1[j+4 ... j+7]            */
        vmulpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0     /* two independent chains      */
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %r8                 /* 8 elements = 64 bytes       */
        jmp     .L1_vec

.L1_vecdone:
        /* horizontal reduction of the 8 partial sums -> xmm0[0]      */
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0

.L1_tail:                               /* j = 8*floor(n/8) .. n-1     */
        cmpq    %rbx, %r8
        jae     .L1_taildone
        vmovsd  (%rcx,%r8,8), %xmm2     /* A[i][j]                     */
        vmulsd  (%r13,%r8,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        incq    %r8
        jmp     .L1_tail

.L1_taildone:
        vaddsd  (%r12,%rdi,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r12,%rdi,8)    /* x1[i] += total              */

        addq    %r11, %rcx              /* next row of A               */
        incq    %rdi
        cmpq    %rbx, %rdi
        jb      .L1_row

/* =================================================================
 * kernel 2:  x2 += A^T * y_2   (done row-wise for unit stride)
 * ================================================================= */
        movq    %r9, %rcx               /* rcx = pointer to row i of A */
        xorq    %rdi, %rdi              /* i = 0                       */

.L2_row:
        vbroadcastsd (%r15,%rdi,8), %ymm3   /* ymm3 = y_2[i] in all 4 lanes */

        xorq    %r8, %r8                /* j = 0                       */
.L2_vec:
        cmpq    %rdx, %r8
        jae     .L2_vecdone
        vmovupd (%rcx,%r8,8),    %ymm4  /* A[i][j ... j+3]             */
        vmovupd 32(%rcx,%r8,8),  %ymm5  /* A[i][j+4 ... j+7]           */
        vmovupd (%r14,%r8,8),    %ymm6  /* x2[j ... j+3]               */
        vmovupd 32(%r14,%r8,8),  %ymm7  /* x2[j+4 ... j+7]             */
        vmulpd  %ymm3, %ymm4, %ymm4
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm5, %ymm7, %ymm7
        vmovupd %ymm6, (%r14,%r8,8)
        vmovupd %ymm7, 32(%r14,%r8,8)
        addq    $8, %r8
        jmp     .L2_vec

.L2_vecdone:
.L2_tail:                               /* j = 8*floor(n/8) .. n-1     */
        cmpq    %rbx, %r8
        jae     .L2_taildone
        vmovsd  (%r14,%r8,8), %xmm4     /* x2[j]                       */
        vmovsd  (%rcx,%r8,8), %xmm5     /* A[i][j]                     */
        vmulsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r14,%r8,8)
        incq    %r8
        jmp     .L2_tail

.L2_taildone:
        addq    %r11, %rcx              /* next row of A               */
        incq    %rdi
        cmpq    %rbx, %rdi
        jb      .L2_row

/* =================================================================
 * epilogue
 * ================================================================= */
        vzeroupper
        popq    %rbx
        popq    %r12
        popq    %r13
        popq    %r14
        popq    %r15
        ret

        .size   mvt, .-mvt
        .section .note.GNU-stack,"",@progbits
