/*
 * gemver implementation in x86-64 assembly (AT&T syntax)
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x,
 *             const double *y, const double *z)
 *
 * Computes in order:
 *   1. A = A + u1*v1^T + u2*v2^T
 *   2. x = x + beta*A^T*y + z
 *   3. w = w + alpha*A*x
 *
 * A is n x n row-major. All vectors have n elements.
 */

    .text
    .globl gemver
    .type gemver, @function

/*
 * System V x86-64 calling convention:
 * Integer/pointer args (in order): rdi, rsi, rdx, rcx, r8, r9
 * Float args (in order): xmm0, xmm1, xmm2, xmm3, xmm4, xmm5
 *
 * Function signature:
 *   gemver(long n, double alpha, double beta, double *A,
 *          const double *u1, const double *v1,
 *          const double *u2, const double *v2,
 *          double *w, double *x,
 *          const double *y, const double *z)
 *
 * Args in registers:
 *   rdi  = n
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rdx  = A
 *   rcx  = u1
 *   r8   = v1
 *
 * Args on stack (in order after the 6 register args):
 *   [rsp+0]  = u2
 *   [rsp+8]  = v2
 *   [rsp+16] = w
 *   [rsp+24] = x
 *   [rsp+32] = y
 *   [rsp+40] = z
 */

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    /* Allocate space for locals and push callee-saved registers */
    subq    $16, %rsp           /* local space */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10

    /* Save alpha and beta */
    movsd   %xmm0, -8(%rbp)     /* alpha */
    movsd   %xmm1, -16(%rbp)    /* beta */

    /* Load stack arguments.
     * At entry, RSP pointed to u2.
     * We pushed: rbp, then sub 16, then 6 pushes (rbx,r12,r13,r14,r15,r11,r10) = 6*8=48
     * Total offset from entry RSP: 8 (rbp) + 16 (sub) + 48 (pushes) = 72
     * So entry_RSP = current_RSP + 72
     * u2 at entry_RSP + 0 = current_RSP + 72
     * v2 at entry_RSP + 8 = current_RSP + 80
     * w  at entry_RSP + 16 = current_RSP + 88
     * x  at entry_RSP + 24 = current_RSP + 96
     * y  at entry_RSP + 32 = current_RSP + 104
     * z  at entry_RSP + 40 = current_RSP + 112
     */
    movq    72(%rsp),  %r12     /* u2 */
    movq    80(%rsp),  %r13     /* v2 */
    movq    88(%rsp),  %r14     /* w */
    movq    96(%rsp),  %r15     /* x */
    movq    104(%rsp), %r11     /* y */
    movq    112(%rsp), %r10     /* z */

    /* Register map:
     * rdi = n
     * rdx = A
     * rcx = u1
     * r8  = v1
     * r12 = u2
     * r13 = v2
     * r14 = w
     * r15 = x
     * r11 = y
     * r10 = z
     * -8(%rbp)  = alpha
     * -16(%rbp) = beta
     * Available for temporaries: rax, rbx, rsi, rdi (but rdi=n, rsi unused)
     */

    /* Check n */
    cmpq    $0, %rdi
    je      .Ldone

    /* ============================================================
     * STEP 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
     * for i = 0..n-1, j = 0..n-1
     * ============================================================ */
    xorq    %rax, %rax            /* i = 0 */

.Ls1_i:
    cmpq    %rdi, %rax
    jge     .Ls1_end

    /* Load u1[i] and u2[i] */
    movsd   (%rcx, %rax, 8), %xmm0    /* u1[i] */
    movsd   (%r12, %rax, 8), %xmm1   /* u2[i] */

    /* row_ptr = A + i*n*8 */
    movq    %rdi, %rsi
    imulq   %rax, %rsi
    lea     (%rdx, %rsi, 8), %rsi     /* rsi = &A[i*n] */

    xorq    %rbx, %rbx            /* j = 0 */

.Ls1_j:
    cmpq    %rdi, %rbx
    jge     .Ls1_i_done

    /* Load A[i*n+j] */
    movsd   (%rsi, %rbx, 8), %xmm2

    /* A[i*n+j] += u1[i] * v1[j] */
    movapd  %xmm0, %xmm3
    movsd   (%r8, %rbx, 8), %xmm4     /* v1[j] */
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    /* A[i*n+j] += u2[i] * v2[j] */
    movapd  %xmm1, %xmm3
    movsd   (%r13, %rbx, 8), %xmm4     /* v2[j] */
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    /* Store back */
    movsd   %xmm2, (%rsi, %rbx, 8)

    incq    %rbx
    jmp     .Ls1_j

.Ls1_i_done:
    incq    %rax
    jmp     .Ls1_i

.Ls1_end:

    /* ============================================================
     * STEP 2: x[i] = x[i] + beta * (A^T * y)[i] + z[i]
     * (A^T * y)[i] = sum_j A[j*n + i] * y[j]
     * ============================================================ */
    xorq    %rax, %rax            /* i = 0 */

.Ls2_i:
    cmpq    %rdi, %rax
    jge     .Ls2_end

    /* acc = 0 */
    xorpd   %xmm0, %xmm0

    xorq    %rbx, %rbx            /* j = 0 */

.Ls2_j:
    cmpq    %rdi, %rbx
    jge     .Ls2_j_done

    /* A[j*n + i] */
    movq    %rdi, %rsi
    imulq   %rbx, %rsi
    addq    %rax, %rsi
    movsd   (%rdx, %rsi, 8), %xmm1    /* A[j*n+i] */

    /* y[j] */
    movsd   (%r11, %rbx, 8), %xmm2    /* y[j] */

    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0

    incq    %rbx
    jmp     .Ls2_j

.Ls2_j_done:

    /* x[i] = x[i] + beta * acc + z[i] */
    movsd   -16(%rbp), %xmm1       /* beta */
    mulsd   %xmm1, %xmm0           /* beta * acc */

    movsd   (%r15, %rax, 8), %xmm1 /* x[i] */
    addsd   %xmm0, %xmm1
    movsd   (%r10, %rax, 8), %xmm2 /* z[i] */
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r15, %rax, 8) /* store x[i] */

    incq    %rax
    jmp     .Ls2_i

.Ls2_end:

    /* ============================================================
     * STEP 3: w[i] = w[i] + alpha * (A * x)[i]
     * (A * x)[i] = sum_j A[i*n+j] * x[j]
     * ============================================================ */
    xorq    %rax, %rax            /* i = 0 */

.Ls3_i:
    cmpq    %rdi, %rax
    jge     .Ls3_end

    /* acc = 0 */
    xorpd   %xmm0, %xmm0

    /* row_ptr = A + i*n*8 */
    movq    %rdi, %rsi
    imulq   %rax, %rsi
    lea     (%rdx, %rsi, 8), %rsi     /* rsi = &A[i*n] */

    xorq    %rbx, %rbx            /* j = 0 */

.Ls3_j:
    cmpq    %rdi, %rbx
    jge     .Ls3_j_done

    /* A[i*n+j] * x[j] */
    movsd   (%rsi, %rbx, 8), %xmm1    /* A[i*n+j] */
    movsd   (%r15, %rbx, 8), %xmm2    /* x[j] */
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0

    incq    %rbx
    jmp     .Ls3_j

.Ls3_j_done:

    /* w[i] = w[i] + alpha * acc */
    movsd   -8(%rbp), %xmm1        /* alpha */
    mulsd   %xmm1, %xmm0           /* alpha * acc */
    movsd   (%r14, %rax, 8), %xmm1 /* w[i] */
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r14, %rax, 8) /* store w[i] */

    incq    %rax
    jmp     .Ls3_i

.Ls3_end:

.Ldone:
    /* Epilogue */
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    leave
    ret

    .size gemver, .-gemver
