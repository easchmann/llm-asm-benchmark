    .text
    .globl  gemver
    .type   gemver, @function

/*
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x,
 *             const double *y, const double *z)
 *
 * Integer args:  rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
 * FP args:       xmm0=alpha, xmm1=beta
 * Stack args at entry: 8(%rsp)=w, 16(%rsp)=x, 24(%rsp)=y, 32(%rsp)=z
 *
 * Computes:
 *   A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 *   x[j]    += beta * sum_i A[i][j]*y[i]  +  z[j]
 *   w[i]    += alpha * sum_j A[i][j]*x[j]
 */

/* Local scratch frame layout, relative to %rbp (set up AFTER the register
 * pushes, so it never overlaps the saved registers):
 *   -8(%rbp)  : v1
 *  -16(%rbp)  : v2
 *  -24(%rbp)  : u1
 *  -32(%rbp)  : u2
 *  -40(%rbp)  : alpha
 *  -48(%rbp)  : beta
 *  -56(%rbp)  : z
 */

gemver:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    mov     %rsp, %rbp
    sub     $64, %rsp
    and     $-32, %rsp              /* align scratch (rbp still addresses it) */

    /* Stack args: 6 pushes (48 bytes) + return address (8) = 56 bytes
     * below the original %rsp, so caller's 8(%rsp_entry) is at 56+8 = 64(%rbp)
     * ... but %rbp == %rsp after the pushes, so:
     *   56(%rbp) = return address
     *   64(%rbp) = w, 72(%rbp) = x, 80(%rbp) = y, 88(%rbp) = z
     */
    mov     64(%rbp), %r13          /* w */
    mov     72(%rbp), %r14          /* x */
    mov     80(%rbp), %r15          /* y */
    mov     88(%rbp), %rax          /* z */

    /* save everything we need into scratch before clobbering registers */
    mov     %rcx, -8(%rbp)          /* v1 */
    mov     %r9,  -16(%rbp)         /* v2 */
    mov     %rdx, -24(%rbp)         /* u1 */
    mov     %r8,  -32(%rbp)         /* u2 */
    vmovsd  %xmm0, -40(%rbp)        /* alpha */
    vmovsd  %xmm1, -48(%rbp)        /* beta  */
    mov     %rax, -56(%rbp)         /* z */

    mov     %rdi, %rbx              /* rbx = n */
    test    %rbx, %rbx
    jle     .Ldone

/* ======================================================================
 * Phase 1 + 2 (fused, row-major unit stride):
 *   for i:
 *     row = A + i*n ;  a=u1[i] ; b=u2[i] ; c=beta*y[i]
 *     for j: t = row[j] + a*v1[j] + b*v2[j]
 *            row[j] = t
 *            x[j]  += c*t
 * ==================================================================== */

    vbroadcastsd    -48(%rbp), %ymm15           /* beta */

    mov     %rsi, %r8               /* row = A */
    xor     %r9, %r9                /* i = 0 */
.Lp12_i:
    mov     -24(%rbp), %r10                     /* u1 */
    vbroadcastsd    (%r10,%r9,8), %ymm13        /* u1[i] */
    mov     -32(%rbp), %r10                     /* u2 */
    vbroadcastsd    (%r10,%r9,8), %ymm12        /* u2[i] */
    vbroadcastsd    (%r15,%r9,8), %ymm11        /* y[i] */
    vmulpd  %ymm15, %ymm11, %ymm11              /* c = beta*y[i] */

    mov     -8(%rbp),  %rcx         /* v1 */
    mov     -16(%rbp), %r11         /* v2 */

    xor     %rax, %rax              /* j = 0 */
    mov     %rbx, %r10
    and     $-4, %r10               /* n4 */
    je      .Lp12_j1

.Lp12_j4:
    vmovupd (%r8,%rax,8),  %ymm0                /* A[i][j..j+3] */
    vmovupd (%rcx,%rax,8), %ymm1                /* v1[j..] */
    vmovupd (%r11,%rax,8), %ymm2                /* v2[j..] */
    vfmadd231pd     %ymm13, %ymm1, %ymm0        /* += u1[i]*v1 */
    vfmadd231pd     %ymm12, %ymm2, %ymm0        /* += u2[i]*v2 */
    vmovupd %ymm0, (%r8,%rax,8)                 /* store updated A */
    vmovupd (%r14,%rax,8), %ymm3                /* x[j..] */
    vfmadd231pd     %ymm11, %ymm0, %ymm3        /* x += c*t */
    vmovupd %ymm3, (%r14,%rax,8)
    add     $4, %rax
    cmp     %r10, %rax
    jb      .Lp12_j4

.Lp12_j1:
    cmp     %rbx, %rax
    jae     .Lp12_i_next
.Lp12_j1_loop:
    vmovsd  (%r8,%rax,8),  %xmm0
    vmovsd  (%rcx,%rax,8), %xmm1
    vmovsd  (%r11,%rax,8), %xmm2
    vfmadd231sd     %xmm13, %xmm1, %xmm0
    vfmadd231sd     %xmm12, %xmm2, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)
    vmovsd  (%r14,%rax,8), %xmm3
    vfmadd231sd     %xmm11, %xmm0, %xmm3
    vmovsd  %xmm3, (%r14,%rax,8)
    inc     %rax
    cmp     %rbx, %rax
    jb      .Lp12_j1_loop

.Lp12_i_next:
    lea     (,%rbx,8), %rax
    add     %rax, %r8               /* row += n*8 */
    inc     %r9
    cmp     %rbx, %r9
    jb      .Lp12_i

/* ======================================================================
 * Phase 2b:  x[j] += z[j]
 * ==================================================================== */
    mov     -56(%rbp), %r12         /* z */
    xor     %rax, %rax
    mov     %rbx, %r10
    and     $-4, %r10
    je      .Lpz_1
.Lpz_4:
    vmovupd (%r14,%rax,8), %ymm0
    vaddpd  (%r12,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rax,8)
    add     $4, %rax
    cmp     %r10, %rax
    jb      .Lpz_4
.Lpz_1:
    cmp     %rbx, %rax
    jae     .Lp3
.Lpz_1_loop:
    vmovsd  (%r14,%rax,8), %xmm0
    vaddsd  (%r12,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rax,8)
    inc     %rax
    cmp     %rbx, %rax
    jb      .Lpz_1_loop

/* ======================================================================
 * Phase 3:  w[i] += alpha * sum_j A[i][j] * x[j]
 * ==================================================================== */
.Lp3:
    mov     %rsi, %r8               /* row = A */
    xor     %r9, %r9                /* i = 0 */
.Lp3_i:
    vxorpd  %xmm4, %xmm4, %xmm4     /* acc0 (zeroes full ymm4) */
    vxorpd  %xmm5, %xmm5, %xmm5     /* acc1 */

    xor     %rax, %rax
    mov     %rbx, %r10
    and     $-8, %r10               /* n8 */
    je      .Lp3_j4

.Lp3_j8:
    vmovupd (%r8,%rax,8),    %ymm0
    vmovupd 32(%r8,%rax,8),  %ymm1
    vfmadd231pd     (%r14,%rax,8),   %ymm0, %ymm4
    vfmadd231pd     32(%r14,%rax,8), %ymm1, %ymm5
    add     $8, %rax
    cmp     %r10, %rax
    jb      .Lp3_j8

.Lp3_j4:
    vaddpd  %ymm5, %ymm4, %ymm4
    mov     %rbx, %r10
    and     $-4, %r10
    cmp     %r10, %rax
    jae     .Lp3_j1
.Lp3_j4_loop:
    vmovupd (%r8,%rax,8), %ymm0
    vfmadd231pd     (%r14,%rax,8), %ymm0, %ymm4
    add     $4, %rax
    cmp     %r10, %rax
    jb      .Lp3_j4_loop

.Lp3_j1:
    /* horizontal sum of ymm4 -> xmm4 */
    vextractf128    $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm4
    vunpckhpd       %xmm4, %xmm4, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4

    cmp     %rbx, %rax
    jae     .Lp3_store
.Lp3_j1_loop:
    vmovsd  (%r8,%rax,8), %xmm0
    vfmadd231sd     (%r14,%rax,8), %xmm0, %xmm4
    inc     %rax
    cmp     %rbx, %rax
    jb      .Lp3_j1_loop

.Lp3_store:
    vmulsd  -40(%rbp), %xmm4, %xmm4             /* alpha * dot */
    vaddsd  (%r13,%r9,8), %xmm4, %xmm4          /* + w[i] */
    vmovsd  %xmm4, (%r13,%r9,8)

    lea     (,%rbx,8), %rax
    add     %rax, %r8
    inc     %r9
    cmp     %rbx, %r9
    jb      .Lp3_i

.Ldone:
    vzeroupper
    mov     %rbp, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   gemver, .-gemver
    .section        .note.GNU-stack,"",@progbits
