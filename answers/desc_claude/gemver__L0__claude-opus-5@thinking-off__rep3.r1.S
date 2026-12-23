    .text
    .globl gemver
    .type gemver, @function

/*
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * rdi  = n
 * xmm0 = alpha
 * xmm1 = beta
 * rsi  = A
 * rdx  = u1
 * rcx  = v1
 * r8   = u2
 * r9   = v2
 * 16(%rbp) = w
 * 24(%rbp) = x
 * 32(%rbp) = y
 * 40(%rbp) = z
 *
 * Stack frame (after push rbp; push rbx,r12,r13,r14,r15; sub 120):
 *   -8(%rbp)  .. -40(%rbp)  : saved rbx,r12,r13,r14,r15 (pushed)
 *   locals start at -56(%rbp) and below -- must be below the pushes.
 *   Pushes occupy -8,-16,-24,-32,-40.  Locals from -48 downward.
 */

#define L_ALPHA  -48
#define L_BETA   -56
#define L_W      -64
#define L_X      -72
#define L_Y      -80
#define L_Z      -88
#define L_U1     -96
#define L_V1     -104
#define L_U2     -112
#define L_V2     -120
#define L_A      -128
#define L_N      -136

gemver:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx                    /* -8(%rbp)  */
    push    %r12                    /* -16(%rbp) */
    push    %r13                    /* -24(%rbp) */
    push    %r14                    /* -32(%rbp) */
    push    %r15                    /* -40(%rbp) */
    sub     $144, %rsp              /* locals: -48(%rbp) .. -184(%rbp) */

    test    %rdi, %rdi
    jle     .Ldone

    /* load stack args */
    mov     16(%rbp), %r10          /* w */
    mov     24(%rbp), %r11          /* x */
    mov     32(%rbp), %r14          /* y */
    mov     40(%rbp), %r15          /* z */

    mov     %r10, L_W(%rbp)
    mov     %r11, L_X(%rbp)
    mov     %r14, L_Y(%rbp)
    mov     %r15, L_Z(%rbp)
    mov     %rdx, L_U1(%rbp)
    mov     %rcx, L_V1(%rbp)
    mov     %r8,  L_U2(%rbp)
    mov     %r9,  L_V2(%rbp)
    mov     %rsi, L_A(%rbp)
    mov     %rdi, L_N(%rbp)
    vmovsd  %xmm0, L_ALPHA(%rbp)
    vmovsd  %xmm1, L_BETA(%rbp)

/* ---------------------------------------------------------------- */
/* Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]                    */
/* ---------------------------------------------------------------- */

    mov     L_A(%rbp), %rsi         /* row pointer = A */
    xor     %rbx, %rbx              /* i = 0 */
    mov     L_N(%rbp), %rdi         /* n */
    mov     %rdi, %r9
    and     $-4, %r9                /* n4 = n & ~3 */
    mov     L_V1(%rbp), %r14        /* v1 */
    mov     L_V2(%rbp), %r15        /* v2 */
    mov     L_U1(%rbp), %r12        /* u1 */
    mov     L_U2(%rbp), %r13        /* u2 */

.Lp1_i:
    vbroadcastsd (%r12,%rbx,8), %ymm2    /* u1[i] */
    vbroadcastsd (%r13,%rbx,8), %ymm3    /* u2[i] */

    xor     %rcx, %rcx              /* j = 0 */
    test    %r9, %r9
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
    cmp     %r9, %rcx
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

    mov     L_A(%rbp), %rsi         /* row pointer = A */
    mov     L_X(%rbp), %r11         /* x */
    mov     L_Y(%rbp), %r12         /* y */
    mov     L_N(%rbp), %rdi         /* n */
    mov     %rdi, %r9
    and     $-4, %r9
    xor     %rbx, %rbx              /* j = 0 */

.Lp2_j:
    vmovsd  L_BETA(%rbp), %xmm2     /* beta */
    vmulsd  (%r12,%rbx,8), %xmm2, %xmm2  /* beta*y[j] */
    vbroadcastsd %xmm2, %ymm2

    xor     %rcx, %rcx              /* i = 0 */
    test    %r9, %r9
    jle     .Lp2_tail

.Lp2_i4:
    vmovupd (%rsi,%rcx,8), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm0
    vmovupd (%r11,%rcx,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rcx,8)
    add     $4, %rcx
    cmp     %r9, %rcx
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
/* Phase 3: x[i] += z[i]                                            */
/* ---------------------------------------------------------------- */

    mov     L_X(%rbp), %r11         /* x */
    mov     L_Z(%rbp), %r13         /* z */
    mov     L_N(%rbp), %rdi
    mov     %rdi, %r9
    and     $-4, %r9
    xor     %rcx, %rcx
    test    %r9, %r9
    jle     .Lp3_tail

.Lp3_i4:
    vmovupd (%r11,%rcx,8), %ymm0
    vaddpd  (%r13,%rcx,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rcx,8)
    add     $4, %rcx
    cmp     %r9, %rcx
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
    mov     L_A(%rbp), %rsi         /* row pointer = A */
    mov     L_W(%rbp), %r10         /* w */
    mov     L_X(%rbp), %r11         /* x */
    mov     L_N(%rbp), %rdi
    mov     %rdi, %r9
    and     $-4, %r9
    xor     %rbx, %rbx              /* i = 0 */

.Lp4_i:
    vxorpd  %xmm4, %xmm4, %xmm4     /* acc vector (zeroes ymm4) */
    vxorpd  %xmm5, %xmm5, %xmm5     /* acc scalar */

    xor     %rcx, %rcx              /* j = 0 */
    test    %r9, %r9
    jle     .Lp4_tail

.Lp4_j4:
    vmovupd (%rsi,%rcx,8), %ymm0
    vmulpd  (%r11,%rcx,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    add     $4, %rcx
    cmp     %r9, %rcx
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
    vmulsd  L_ALPHA(%rbp), %xmm4, %xmm4     /* * alpha */
    vaddsd  (%r10,%rbx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r10,%rbx,8)

    lea     (%rsi,%rdi,8), %rsi
    inc     %rbx
    cmp     %rdi, %rbx
    jb      .Lp4_i

.Ldone:
    vzeroupper
    add     $144, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
