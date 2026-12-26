# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# x1[i] += sum_j A[i*n + j]     * y_1[j];
# x2[i] += sum_j A[j*n + i]     * y_2[j];
#
# System V ABI:
#   %rdi = n, %rsi = x1, %rdx = x2, %rcx = y_1, %r8 = y_2, %r9 = A

    .text
    .globl  mvt
    .type   mvt, @function
    .p2align 4
mvt:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp              /* %rbp = n                       */
    movq    %r9,  %r12              /* %r12 = A                       */
    movq    %rcx, %r13              /* %r13 = y_1                     */
    movq    %r8,  %r14              /* %r14 = y_2                     */
    /*                          %rsi = x1, %rdx = x2 (kept in place) */

/* ------------------------------------------------------------------ */
/* Part 1:  x1[i] += A[i*n .. i*n+n-1] . y_1[0 .. n-1]                 */
/*          i-outer, dot product in j                                 */
/* ------------------------------------------------------------------ */
    xorl    %r15d, %r15d            /* i = 0                          */
.Lp1i:
    movq    %r15, %rax
    imulq   %rbp, %rax              /* i * n                          */
    leaq    (%r12,%rax,8), %r10     /* %r10 = &A[i*n]                 */

    vxorpd  %ymm0, %ymm0, %ymm0     /* partial sums, lanes j&7 in 0..7  */
    vxorpd  %ymm1, %ymm1, %ymm1     /* partial sums, lanes j&7 in 8..15 */
    movq    %rbp, %r11
    andq    $-16, %r11              /* vector limit: n - (n % 16)     */
    xorl    %ecx, %ecx              /* j = 0                          */
.Lp1v:
    vmovupd (%r10,%rcx,8), %ymm2    /* A[i][j .. j+7]                 */
    vmovupd (%r13,%rcx,8), %ymm3    /* y_1[j .. j+7]                  */
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovupd 64(%r10,%rcx,8), %ymm2  /* A[i][j+8 .. j+15]              */
    vmovupd 64(%r13,%rcx,8), %ymm3  /* y_1[j+8 .. j+15]               */
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    addq    $16, %rcx
    cmpq    %r11, %rcx
    jb      .Lp1v

    vxorpd  %xmm4, %xmm4, %xmm4     /* scalar tail accumulator        */
.Lp1t:
    cmpq    %rbp, %rcx
    jae     .Lp1r
    vmovsd  (%r10,%rcx,8), %xmm2
    vmulsd  (%r13,%rcx,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    incq    %rcx
    jmp     .Lp1t

.Lp1r:
    /* horizontal reduction of the vector partial sums            */
    vaddpd          %ymm1, %ymm0, %ymm0
    vextractf128    $1, %ymm0, %xmm1
    vaddpd          %xmm1, %xmm0, %xmm0     /* [p0+p2, p1+p3]    */
    vunpckhpd       %xmm0, %xmm0, %xmm2     /* lane0 = p1+p3     */
    vaddsd          %xmm2, %xmm0, %xmm0     /* p0+p2 + p1+p3     */
    vaddsd          %xmm4, %xmm0, %xmm0     /* + scalar tail sum */
    vaddsd          (%rsi,%r15,8), %xmm0, %xmm0  /* + old x1[i]  */
    vmovsd          %xmm0, (%rsi,%r15,8)         /* x1[i] = res  */

    incq    %r15
    cmpq    %rbp, %r15
    jb      .Lp1i

/* ------------------------------------------------------------------ */
/* Part 2:  x2[i] += A[j*n + i] * y_2[j]                               */
/* Written as j-outer / i-inner.  Every element x2[i] still receives   */
/* its terms in ascending-j order, exactly as in the reference loop,   */
/* while the inner loop touches contiguous memory.                      */
/* ------------------------------------------------------------------ */
    xorl    %r15d, %r15d            /* j = 0                          */
.Lp2j:
    movq    %r15, %rax
    imulq   %rbp, %rax              /* j * n                          */
    leaq    (%r12,%rax,8), %r10     /* %r10 = &A[j*n]                 */
    vmovsd          (%r14,%r15,8), %xmm3
    vbroadcastsd    %xmm3, %ymm3            /* y_2[j] in all lanes     */

    xorl    %ecx, %ecx              /* i = 0                          */
    movq    %rbp, %r11
    andq    $-16, %r11              /* vector limit: n - (n % 16)     */
.Lp2v:
    vmovupd (%r10,%rcx,8), %ymm2    /* A[j*n + i .. i+7]              */
    vmulpd  %ymm3, %ymm2, %ymm2
    vmovupd (%rdx,%rcx,8), %ymm4    /* x2[i .. i+7]                   */
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%rcx,8)

    vmovupd 64(%r10,%rcx,8), %ymm2  /* A[j*n + i+8 .. i+15]           */
    vmulpd  %ymm3, %ymm2, %ymm2
    vmovupd 64(%rdx,%rcx,8), %ymm4
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, 64(%rdx,%rcx,8)

    addq    $16, %rcx
    cmpq    %r11, %rcx
    jb      .Lp2v

.Lp2t:                              /* scalar tail: i = limit .. n-1  */
    cmpq    %rbp, %rcx
    jae     .Lp2d
    vmovsd  (%r10,%rcx,8), %xmm2
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  (%rdx,%rcx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .Lp2t
.Lp2d:
    incq    %r15
    cmpq    %rbp, %r15
    jb      .Lp2j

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
