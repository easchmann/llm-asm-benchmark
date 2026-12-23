/* ---------------------------------------------------------------
 * gemver -- x86-64 (AVX) implementation of the GEMVER kernel
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 * A is n x n, row-major.  A, w and x are read/updated in place.
 *
 * System V register use:
 *   rdi = n,  xmm0 = alpha,  xmm1 = beta
 *   rsi = A,  rdx = u1,  rcx = v1,  r8 = u2,  r9 = v2
 *   stack: w, x, y, z
 * --------------------------------------------------------------- */

        .text
        .globl  gemver
        .type   gemver, @function
gemver:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* five pushes = 40 bytes: stack arguments move from
           8/16/24/32(%rsp) to 48/56/64/72(%rsp)                 */
        movq    48(%rsp), %r10          /* w  */
        movq    56(%rsp), %r11          /* x  */
        movq    64(%rsp), %rbx          /* y  */
        movq    72(%rsp), %r12          /* z  */

        movq    %rdi, %r15
        andq    $-4, %r15               /* r15 = n & ~3 : vector bound */

        /* =================================================================
           step 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
           ================================================================= */
        xorq    %rax, %rax              /* i = 0 */
.L1_rows:
        cmpq    %rdi, %rax
        jge     .L1_done

        movq    %rax, %r13
        imulq   %rdi, %r13
        leaq    (%rsi,%r13,8), %r13     /* r13 = &A[i][0] */

        vbroadcastsd (%rdx,%rax,8), %ymm2      /* u1[i] */
        vbroadcastsd (%r8,%rax,8),  %ymm3      /* u2[i] */

        xorq    %r14, %r14              /* j = 0 */
.L1_vec:
        cmpq    %r15, %r14
        jge     .L1_scal
        vmovupd (%rcx,%r14,8), %ymm4            /* v1[j..] */
        vmulpd  %ymm2, %ymm4, %ymm4             /* u1*v1   */
        vmovupd (%r9,%r14,8),   %ymm5            /* v2[j..] */
        vmulpd  %ymm3, %ymm5, %ymm5             /* u2*v2   */
        vaddpd  %ymm5, %ymm4, %ymm4             /* sum of both products */
        vmovupd (%r13,%r14,8), %ymm5
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%r13,%r14,8)
        addq    $4, %r14
        jmp     .L1_vec

.L1_scal:
        cmpq    %rdi, %r14
        jge     .L1_next
        vmovsd  (%rdx,%rax,8), %xmm4            /* u1[i] */
        vmulsd  (%rcx,%r14,8), %xmm4, %xmm4
        vmovsd  (%r8,%rax,8),  %xmm5            /* u2[i] */
        vmulsd  (%r9,%r14,8),  %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vaddsd  (%r13,%r14,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%r14,8)
        addq    $1, %r14
        jmp     .L1_scal

.L1_next:
        addq    $1, %rax
        jmp     .L1_rows
.L1_done:

        /* =================================================================
           step 2:  x += beta * A^T * y   (A is already fully updated)
                    for every row r:  t = beta*y[r]; x[c] += t*A[r][c]
           ================================================================= */
        xorq    %r14, %r14              /* r = 0 */
.L2_rows:
        cmpq    %rdi, %r14
        jge     .L2_done

        movq    %r14, %r13
        imulq   %rdi, %r13
        leaq    (%rsi,%r13,8), %r13     /* r13 = &A[r][0] */

        vmovsd  (%rbx,%r14,8), %xmm5            /* y[r]        */
        vmulsd  %xmm1, %xmm5, %xmm5             /* t = beta*y  */
        vbroadcastsd %xmm5, %ymm2

        xorq    %rax, %rax              /* c = 0 */
.L2_vec:
        cmpq    %r15, %rax
        jge     .L2_scal
        vmovupd (%r13,%rax,8), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vmovupd (%r11,%rax,8), %ymm4
        vaddpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%r11,%rax,8)
        addq    $4, %rax
        jmp     .L2_vec

.L2_scal:
        cmpq    %rdi, %rax
        jge     .L2_next
        vmovsd  (%r13,%rax,8), %xmm3
        vmulsd  %xmm5, %xmm3, %xmm3
        vaddsd  (%r11,%rax,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r11,%rax,8)
        addq    $1, %rax
        jmp     .L2_scal

.L2_next:
        addq    $1, %r14
        jmp     .L2_rows
.L2_done:

        /* =================================================================
           step 3:  x += z
           ================================================================= */
        xorq    %rax, %rax
.L3_vec:
        cmpq    %r15, %rax
        jge     .L3_scal
        vmovupd (%r11,%rax,8), %ymm2
        vmovupd (%r12,%rax,8), %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%r11,%rax,8)
        addq    $4, %rax
        jmp     .L3_vec

.L3_scal:
        cmpq    %rdi, %rax
        jge     .L3_done
        vmovsd  (%r11,%rax,8), %xmm2
        vaddsd  (%r12,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r11,%rax,8)
        addq    $1, %rax
        jmp     .L3_scal

.L3_done:

        /* =================================================================
           step 4:  w += alpha * A * x   (x holds its final values)
                    w[i] = w[i] + alpha * dot(A[i], x)
           ================================================================= */
        movq    %r15, %rcx
        andq    $-16, %rcx              /* rcx = n & ~15 : unrolled bound */
        xorq    %r14, %r14              /* i = 0 */
.L4_rows:
        cmpq    %rdi, %r14
        jge     .L4_done

        movq    %r14, %r13
        imulq   %rdi, %r13
        leaq    (%rsi,%r13,8), %r13     /* r13 = &A[i][0] */

        xorq    %rax, %rax
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5

.L4_unr:                                /* 16 doubles per iteration */
        cmpq    %rcx, %rax
        jge     .L4_vec
        vmovupd (%r13,%rax,8),   %ymm6
        vmulpd  (%r11,%rax,8),   %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        vmovupd 32(%r13,%rax,8), %ymm7
        vmulpd  32(%r11,%rax,8), %ymm7, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3
        vmovupd 64(%r13,%rax,8), %ymm6
        vmulpd  64(%r11,%rax,8), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4
        vmovupd 96(%r13,%rax,8), %ymm7
        vmulpd  96(%r11,%rax,8), %ymm7, %ymm7
        vaddpd  %ymm7, %ymm5, %ymm5
        addq    $16, %rax
        jmp     .L4_unr

.L4_vec:                                /* 4 doubles per iteration */
        cmpq    %r15, %rax
        jge     .L4_red
        vmovupd (%r13,%rax,8), %ymm6
        vmulpd  (%r11,%rax,8), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        addq    $4, %rax
        jmp     .L4_vec

.L4_red:                                /* horizontal reduction */
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2     /* xmm2[0] = full sum */

        vxorpd  %xmm3, %xmm3, %xmm3
.L4_scal:                               /* scalar remainder of the dot */
        cmpq    %rdi, %rax
        jge     .L4_acc
        vmovsd  (%r13,%rax,8), %xmm4
        vmulsd  (%r11,%rax,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        addq    $1, %rax
        jmp     .L4_scal

.L4_acc:                                /* w[i] += alpha * dot */
        vaddsd  %xmm3, %xmm2, %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  (%r10,%r14,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r10,%r14,8)
        addq    $1, %r14
        jmp     .L4_rows

.L4_done:
        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
