    .text
    .globl gemver
    .type gemver, @function

/*
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * rdi = n
 * xmm0 = alpha
 * xmm1 = beta
 * rsi = A
 * rdx = u1
 * rcx = v1
 * r8  = u2
 * r9  = v2
 * 8(%rsp)  = w
 * 16(%rsp) = x
 * 24(%rsp) = y
 * 32(%rsp) = z
 */

gemver:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* load stack args */
    mov     16(%rbp), %r10          /* w */
    mov     24(%rbp), %r11          /* x */
    mov     32(%rbp), %r12          /* y */
    mov     40(%rbp), %r13          /* z */

    test    %rdi, %rdi
    jle     .Ldone

    /* save frequently needed things in locals on stack */
    sub     $96, %rsp
    mov     %r10, -56(%rbp)         /* w   */
    mov     %r11, -64(%rbp)         /* x   */
    mov     %r12, -72(%rbp)         /* y   */
    mov     %r13, -80(%rbp)         /* z   */
    mov     %rdx, -88(%rbp)         /* u1  */
    mov     %rcx, -96(%rbp)         /* v1  */
    mov     %r8,  -104(%rbp)        /* u2  */
    mov     %r9,  -112(%rbp)        /* v2  */
    mov     %rsi, -120(%rbp)        /* A   */
    mov     %rdi, -128(%rbp)        /* n   */
    vmovsd  %xmm0, -32(%rbp)        /* alpha */
    vmovsd  %xmm1, -40(%rbp)        /* beta  */

/* ---------------------------------------------------------------- */
/* Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]                    */
/* ---------------------------------------------------------------- */

    mov     -120(%rbp), %rsi        /* row pointer = A */
    xor     %rbx, %rbx              /* i = 0 */
.Lp1_i:
    mov     -88(%rbp), %rax
    vbroadcastsd (%rax,%rbx,8), %ymm2    /* u1[i] */
    mov     -104(%rbp), %rax
    vbroadcastsd (%rax,%rbx,8), %ymm3    /* u2[i] */

    mov     -96(%rbp), %r14         /* v1 */
    mov     -112(%rbp), %r15        /* v2 */

    xor     %rcx, %rcx              /* j = 0 */
    mov     -128(%rbp), %rdi        /* n */
    mov     %rdi, %r8
    and     $-4, %r8                /* n4 = n & ~3 */
    cmp     $0, %r8
    jle     .Lp1_tail

.Lp1_j4:
    vmovupd (%r14,%rcx,8), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm0
    vmovupd (%r15,%rcx,8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rsi,%rcx,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rcx,8)
    add     $4, %rcx
    cmp     %r8, %rcx
    jb      .Lp1_j4

.Lp1_tail:
    cmp     %rdi, %rcx
    jae     .Lp1_next
.Lp1_j1:
    vmovsd  (%r14,%rcx,8), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  (%r15,%rcx,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  (%rsi,%rcx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rcx,8)
    inc     %rcx
    cmp     %rdi, %rcx
    jb      .Lp1_j1

.Lp1_next:
    lea     (%rsi,%rdi,8), %rsi     /* next row */
    inc     %rbx
    cmp     %rdi, %rbx
    jb      .Lp1_i

/* ---------------------------------------------------------------- */
/* Phase 2: x[i] += sum_j beta * A[j][i] * y[j]                     */
/* Traverse row-wise: for each j, x[0..n-1] += (beta*y[j]) * A[j][*]*/
/* ---------------------------------------------------------------- */

    mov     -120(%rbp), %rsi        /* row pointer = A */
    mov     -64(%rbp), %r11         /* x */
    mov     -72(%rbp), %r12         /* y */
    mov     -128(%rbp), %rdi        /* n */
    mov     %rdi, %r8
    and     $-4, %r8
    xor     %rbx, %rbx              /* j = 0 */

.Lp2_j:
    vmovsd  -40(%rbp), %xmm2        /* beta */
    vmulsd  (%r12,%rbx,8), %xmm2, %xmm2  /* beta*y[j] */
    vbroadcastsd %xmm2, %ymm2

    xor     %rcx, %rcx              /* i = 0 */
    cmp     $0, %r8
    jle     .Lp2_tail

.Lp2_i4:
    vmovupd (%rsi,%rcx,8), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm0
    vmovupd (%r11,%rcx,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rcx,8)
    add     $4, %rcx
    cmp     %r8, %rcx
    jb      .Lp2_i4

.Lp2_tail:
    cmp     %rdi, %rcx
    jae     .Lp2_next
.Lp2_i1:
    vmovsd  (%rsi,%rcx,8), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  (%r11,%rcx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rcx,8)
    inc     %rcx
    cmp     %rdi, %rcx
    jb      .Lp2_i1

.Lp2_next:
    lea     (%rsi,%rdi,8), %rsi
    inc     %rbx
    cmp     %rdi, %rbx
    jb      .Lp2_j

/* ---------------------------------------------------------------- */
/* Phase 3: x[i] += z[i]                                           */
/* ---------------------------------------------------------------- */

    mov     -64(%rbp), %r11         /* x */
    mov     -80(%rbp), %r13         /* z */
    mov     -128(%rbp), %rdi
    mov     %rdi, %r8
    and     $-4, %r8
    xor     %rcx, %rcx
    cmp     $0, %r8
    jle     .Lp3_tail

.Lp3_i4:
    vmovupd (%r11,%rcx,8), %ymm0
    vaddpd  (%r13,%rcx,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rcx,8)
    add     $4, %rcx
    cmp     %r8, %rcx
    jb      .Lp3_i4

.Lp3_tail:
    cmp     %rdi, %rcx
    jae     .Lp4
.Lp3_i1:
    vmovsd  (%r11,%rcx,8), %xmm0
    vaddsd  (%r13,%rcx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rcx,8)
    inc     %rcx
    cmp     %rdi, %rcx
    jb      .Lp3_i1

/* ---------------------------------------------------------------- */
/* Phase 4: w[i] += sum_j alpha * A[i][j] * x[j]                    */
/* ---------------------------------------------------------------- */

.Lp4:
    mov     -120(%rbp), %rsi        /* row pointer = A */
    mov     -56(%rbp), %r10         /* w */
    mov     -64(%rbp), %r11         /* x */
    mov     -128(%rbp), %rdi
    mov     %rdi, %r8
    and     $-4, %r8
    xor     %rbx, %rbx              /* i = 0 */

.Lp4_i:
    vxorpd  %ymm4, %ymm4, %ymm4     /* acc vector */
    vxorpd  %xmm5, %xmm5, %xmm5     /* acc scalar */

    xor     %rcx, %rcx              /* j = 0 */
    cmp     $0, %r8
    jle     .Lp4_tail

.Lp4_j4:
    vmovupd (%rsi,%rcx,8), %ymm0
    vmulpd  (%r11,%rcx,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    add     $4, %rcx
    cmp     %r8, %rcx
    jb      .Lp4_j4

.Lp4_tail:
    cmp     %rdi, %rcx
    jae     .Lp4_reduce
.Lp4_j1:
    vmovsd  (%rsi,%rcx,8), %xmm0
    vmulsd  (%r11,%rcx,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5
    inc     %rcx
    cmp     %rdi, %rcx
    jb      .Lp4_j1

.Lp4_reduce:
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  -32(%rbp), %xmm4, %xmm4     /* * alpha */
    vaddsd  (%r10,%rbx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r10,%rbx,8)

    lea     (%rsi,%rdi,8), %rsi
    inc     %rbx
    cmp     %rdi, %rbx
    jb      .Lp4_i

    add     $96, %rsp

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
