/* gemver: x86-64 SysV implementation
 *
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * Incoming register args: rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
 *                          xmm0=alpha, xmm1=beta
 * Incoming stack args (relative to rbp after push rbp/mov rbp,rsp):
 *   16(%rbp)=w, 24(%rbp)=x, 32(%rbp)=y, 40(%rbp)=z
 */

    .text
    .globl gemver
    .type gemver, @function

gemver:
    push    %rbp
    mov     %rsp, %rbp
    sub     $96, %rsp

    /* Local variable offsets from %rbp */
    /* n_loc     = -8   */
    /* alpha_loc = -16  */
    /* beta_loc  = -24  */
    /* A_loc     = -32  */
    /* u1_loc    = -40  */
    /* v1_loc    = -48  */
    /* u2_loc    = -56  */
    /* v2_loc    = -64  */
    /* w_loc     = -72  */
    /* x_loc     = -80  */
    /* y_loc     = -88  */
    /* z_loc     = -96  */

    mov     %rdi, -8(%rbp)
    movsd   %xmm0, -16(%rbp)
    movsd   %xmm1, -24(%rbp)
    mov     %rsi, -32(%rbp)
    mov     %rdx, -40(%rbp)
    mov     %rcx, -48(%rbp)
    mov     %r8,  -56(%rbp)
    mov     %r9,  -64(%rbp)

    mov     16(%rbp), %rax
    mov     %rax, -72(%rbp)
    mov     24(%rbp), %rax
    mov     %rax, -80(%rbp)
    mov     32(%rbp), %rax
    mov     %rax, -88(%rbp)
    mov     40(%rbp), %rax
    mov     %rax, -96(%rbp)

    /* ----------------------------------------------------------------
     * Loop 1:
     * for i: for j: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
     * ---------------------------------------------------------------- */
    mov     -8(%rbp), %rsi        /* n  */
    mov     -32(%rbp), %rdi       /* A  */
    mov     -40(%rbp), %r8        /* u1 */
    mov     -48(%rbp), %r9        /* v1 */
    mov     -56(%rbp), %r10       /* u2 */
    mov     -64(%rbp), %r11       /* v2 */

    xor     %rax, %rax            /* i = 0 */
    test    %rsi, %rsi
    jle     .L1_end
.L1_i:
    movsd   (%r8,%rax,8), %xmm2   /* u1[i] */
    movsd   (%r10,%rax,8), %xmm3  /* u2[i] */

    mov     %rax, %rcx
    imul    %rsi, %rcx            /* i*n */
    lea     (%rdi,%rcx,8), %rdx   /* &A[i*n] */

    xor     %rcx, %rcx            /* j = 0 */
.L1_j:
    movsd   (%rdx,%rcx,8), %xmm0  /* A[i*n+j] */
    movsd   (%r9,%rcx,8), %xmm1   /* v1[j] */
    mulsd   %xmm2, %xmm1          /* u1[i]*v1[j] */
    addsd   %xmm1, %xmm0
    movsd   (%r11,%rcx,8), %xmm1  /* v2[j] */
    mulsd   %xmm3, %xmm1          /* u2[i]*v2[j] */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx,%rcx,8)
    inc     %rcx
    cmp     %rsi, %rcx
    jl      .L1_j

    inc     %rax
    cmp     %rsi, %rax
    jl      .L1_i
.L1_end:

    /* ----------------------------------------------------------------
     * Loop 2:
     * for i: for j: x[i] += beta * A[j*n+i] * y[j]
     * ---------------------------------------------------------------- */
    mov     -8(%rbp), %rsi        /* n */
    mov     -32(%rbp), %rdi       /* A */
    mov     -80(%rbp), %r8        /* x */
    mov     -88(%rbp), %r9        /* y */
    movsd   -24(%rbp), %xmm4      /* beta */

    mov     %rsi, %r11
    shl     $3, %r11              /* stride = n*8 (bytes per row) */

    xor     %rax, %rax            /* i = 0 */
    test    %rsi, %rsi
    jle     .L2_end
.L2_i:
    movsd   (%r8,%rax,8), %xmm0   /* x[i] */

    lea     (%rdi,%rax,8), %rdx   /* &A[0*n+i] */
    xor     %rcx, %rcx            /* j = 0 */
.L2_j:
    movsd   (%rdx), %xmm1         /* A[j*n+i] */
    mulsd   %xmm4, %xmm1          /* beta * A[j*n+i] */
    movsd   (%r9,%rcx,8), %xmm2   /* y[j] */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    add     %r11, %rdx            /* advance to next row */
    inc     %rcx
    cmp     %rsi, %rcx
    jl      .L2_j

    movsd   %xmm0, (%r8,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jl      .L2_i
.L2_end:

    /* ----------------------------------------------------------------
     * Loop 3:
     * for i: x[i] += z[i]
     * ---------------------------------------------------------------- */
    mov     -8(%rbp), %rsi        /* n */
    mov     -80(%rbp), %rdi       /* x */
    mov     -96(%rbp), %rdx       /* z */

    xor     %rax, %rax
    test    %rsi, %rsi
    jle     .L3_end
.L3_i:
    movsd   (%rdi,%rax,8), %xmm0
    movsd   (%rdx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jl      .L3_i
.L3_end:

    /* ----------------------------------------------------------------
     * Loop 4:
     * for i: for j: w[i] += alpha * A[i*n+j] * x[j]
     * ---------------------------------------------------------------- */
    mov     -8(%rbp), %rsi        /* n */
    mov     -32(%rbp), %rdi       /* A */
    mov     -72(%rbp), %r8        /* w */
    mov     -80(%rbp), %r9        /* x */
    movsd   -16(%rbp), %xmm4      /* alpha */

    xor     %rax, %rax            /* i = 0 */
    test    %rsi, %rsi
    jle     .L4_end
.L4_i:
    movsd   (%r8,%rax,8), %xmm0   /* w[i] */

    mov     %rax, %rcx
    imul    %rsi, %rcx            /* i*n */
    lea     (%rdi,%rcx,8), %rdx   /* &A[i*n] */

    xor     %rcx, %rcx            /* j = 0 */
.L4_j:
    movsd   (%rdx,%rcx,8), %xmm1  /* A[i*n+j] */
    mulsd   %xmm4, %xmm1          /* alpha * A[i*n+j] */
    movsd   (%r9,%rcx,8), %xmm2   /* x[j] */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rcx
    cmp     %rsi, %rcx
    jl      .L4_j

    movsd   %xmm0, (%r8,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jl      .L4_i
.L4_end:

    leave
    ret

    .size gemver, .-gemver
