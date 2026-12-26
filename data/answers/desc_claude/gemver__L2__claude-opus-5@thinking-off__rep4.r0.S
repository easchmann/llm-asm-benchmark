/* gemver: BLAS-like vector-matrix kernel
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x,
 *             const double *y, const double *z)
 *
 * SysV AMD64 argument mapping:
 *   rdi      = n
 *   xmm0     = alpha
 *   xmm1     = beta
 *   rsi      = A
 *   rdx      = u1
 *   rcx      = v1
 *   r8       = u2
 *   r9       = v2
 *   16(%rsp) = w      (after no pushes; adjusted below)
 *   24(%rsp) = x
 *   32(%rsp) = y
 *   40(%rsp) = z
 *
 * Steps:
 *   1) A  = A + u1*v1^T + u2*v2^T
 *   2) x  = x + beta * A^T * y + z
 *   3) w  = w + alpha * A * x
 */

    .text
    .globl  gemver
    .type   gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Stack arguments live above the saved rbp/return address. */
    movq    16(%rbp), %r10          /* w */
    movq    24(%rbp), %r11          /* x */
    movq    32(%rbp), %r12          /* y */
    movq    40(%rbp), %r13          /* z */

    /* Keep pointers/scalars in callee-saved slots on the stack frame. */
    subq    $112, %rsp
    movq    %rdi, -56(%rbp)         /* n            */
    movq    %rsi, -64(%rbp)         /* A            */
    movq    %rdx, -72(%rbp)         /* u1           */
    movq    %rcx, -80(%rbp)         /* v1           */
    movq    %r8,  -88(%rbp)         /* u2           */
    movq    %r9,  -96(%rbp)         /* v2           */
    movq    %r10, -104(%rbp)        /* w            */
    movq    %r11, -112(%rbp)        /* x            */
    movq    %r12, -120(%rbp)        /* y            */
    movq    %r13, -128(%rbp)        /* z            */
    vmovsd  %xmm0, -136(%rbp)       /* alpha        */
    vmovsd  %xmm1, -144(%rbp)       /* beta         */

    testq   %rdi, %rdi
    jle     .Ldone

    /* ================================================================
     * Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
     * ================================================================ */
    movq    -64(%rbp), %rsi         /* row pointer = A       */
    xorq    %rbx, %rbx              /* i = 0                 */

.Ls1_row:
    movq    -72(%rbp), %rax
    vbroadcastsd (%rax,%rbx,8), %ymm2       /* u1[i] x4 */
    movq    -88(%rbp), %rax
    vbroadcastsd (%rax,%rbx,8), %ymm3       /* u2[i] x4 */

    movq    -80(%rbp), %rcx         /* v1 */
    movq    -96(%rbp), %r8          /* v2 */
    xorq    %rdx, %rdx              /* j = 0 */

    movq    -56(%rbp), %rdi
    movq    %rdi, %r9
    andq    $-4, %r9                /* n rounded down to multiple of 4 */

.Ls1_vec:
    cmpq    %r9, %rdx
    jge     .Ls1_tail

    vmovupd (%rsi,%rdx,8), %ymm0            /* A[i][j..j+3] */
    vmovupd (%rcx,%rdx,8), %ymm4            /* v1[j..j+3]   */
    vmovupd (%r8,%rdx,8),  %ymm5            /* v2[j..j+3]   */
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rdx,8)

    addq    $4, %rdx
    jmp     .Ls1_vec

.Ls1_tail:
    cmpq    %rdi, %rdx
    jge     .Ls1_row_done

    vmovsd  (%rsi,%rdx,8), %xmm0
    vmovsd  (%rcx,%rdx,8), %xmm4
    vmovsd  (%r8,%rdx,8),  %xmm5
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rdx,8)

    incq    %rdx
    jmp     .Ls1_tail

.Ls1_row_done:
    leaq    (%rsi,%rdi,8), %rsi     /* advance to next row */
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Ls1_row

    /* ================================================================
     * Step 2: x = x + beta * A^T * y + z
     *
     * Computed as a row sweep over A so that memory access stays
     * sequential:  for each row i, x[j] += beta*y[i]*A[i][j].
     * The +z contribution is folded in first.
     * ================================================================ */
    movq    -56(%rbp), %rdi         /* n */
    movq    -112(%rbp), %r11        /* x */
    movq    -128(%rbp), %r13        /* z */

    /* x[j] += z[j] */
    movq    %rdi, %r9
    andq    $-4, %r9
    xorq    %rdx, %rdx
.Ls2_z_vec:
    cmpq    %r9, %rdx
    jge     .Ls2_z_tail
    vmovupd (%r11,%rdx,8), %ymm0
    vaddpd  (%r13,%rdx,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rdx,8)
    addq    $4, %rdx
    jmp     .Ls2_z_vec
.Ls2_z_tail:
    cmpq    %rdi, %rdx
    jge     .Ls2_main
    vmovsd  (%r11,%rdx,8), %xmm0
    vaddsd  (%r13,%rdx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rdx,8)
    incq    %rdx
    jmp     .Ls2_z_tail

.Ls2_main:
    /* accumulate beta * A^T * y row by row */
    movq    -64(%rbp), %rsi         /* row pointer = A */
    movq    -120(%rbp), %r12        /* y */
    xorq    %rbx, %rbx              /* i = 0 */

.Ls2_row:
    vmovsd  -144(%rbp), %xmm1       /* beta */
    vmulsd  (%r12,%rbx,8), %xmm1, %xmm1    /* beta*y[i] */
    vbroadcastsd %xmm1, %ymm1

    xorq    %rdx, %rdx
.Ls2_vec:
    cmpq    %r9, %rdx
    jge     .Ls2_vtail
    vmovupd (%rsi,%rdx,8), %ymm0            /* A[i][j..] */
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  (%r11,%rdx,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rdx,8)
    addq    $4, %rdx
    jmp     .Ls2_vec
.Ls2_vtail:
    cmpq    %rdi, %rdx
    jge     .Ls2_row_done
    vmovsd  (%rsi,%rdx,8), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  (%r11,%rdx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rdx,8)
    incq    %rdx
    jmp     .Ls2_vtail

.Ls2_row_done:
    leaq    (%rsi,%rdi,8), %rsi
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Ls2_row

    /* ================================================================
     * Step 3: w = w + alpha * A * x   (row-wise dot products)
     * ================================================================ */
    movq    -64(%rbp), %rsi         /* row pointer = A */
    movq    -104(%rbp), %r10        /* w */
    movq    -112(%rbp), %r11        /* x */
    vbroadcastsd -136(%rbp), %ymm7  /* alpha x4 (low lane used for scalar) */
    xorq    %rbx, %rbx              /* i = 0 */

.Ls3_row:
    vxorpd  %ymm4, %ymm4, %ymm4     /* acc0 */
    vxorpd  %ymm5, %ymm5, %ymm5     /* acc1 */
    xorq    %rdx, %rdx

    /* 8-wide unrolled main loop */
    movq    %rdi, %r14
    andq    $-8, %r14
.Ls3_v8:
    cmpq    %r14, %rdx
    jge     .Ls3_v4
    vmovupd (%rsi,%rdx,8), %ymm0
    vmovupd 32(%rsi,%rdx,8), %ymm1
    vmulpd  (%r11,%rdx,8), %ymm0, %ymm0
    vmulpd  32(%r11,%rdx,8), %ymm1, %ymm1
    vaddpd  %ymm0, %ymm4, %ymm4
    vaddpd  %ymm1, %ymm5, %ymm5
    addq    $8, %rdx
    jmp     .Ls3_v8

.Ls3_v4:
    cmpq    %r9, %rdx
    jge     .Ls3_reduce
    vmovupd (%rsi,%rdx,8), %ymm0
    vmulpd  (%r11,%rdx,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    addq    $4, %rdx
    jmp     .Ls3_v4

.Ls3_reduce:
    vaddpd  %ymm5, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4     /* xmm4 = horizontal sum */

.Ls3_stail:
    cmpq    %rdi, %rdx
    jge     .Ls3_store
    vmovsd  (%rsi,%rdx,8), %xmm0
    vmulsd  (%r11,%rdx,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    incq    %rdx
    jmp     .Ls3_stail

.Ls3_store:
    vmulsd  %xmm7, %xmm4, %xmm4             /* alpha * dot */
    vaddsd  (%r10,%rbx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r10,%rbx,8)

    leaq    (%rsi,%rdi,8), %rsi
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Ls3_row

.Ldone:
    vzeroupper
    addq    $112, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
