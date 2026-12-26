# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# x1[i] += sum_j A[i*n + j] * y_1[j];
# x2[i] += sum_j A[j*n + i] * y_2[j];
#
# Register map (System V ABI):
#   %rdi = n, %rsi = x1, %rdx = x2, %rcx = y_1, %r8 = y_2, %r9 = A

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

    movq    %rdi, %rbx              /* %rbx = n                      */
    movq    %r9,  %r12              /* %r12 = A                      */
    movq    %rcx, %r13              /* %r13 = y_1                    */
    movq    %r8,  %r14              /* %r14 = y_2                    */
    /*                                     %rsi = x1, %rdx = x2     */

/* ------------------------------------------------------------------ */
/* First loop: x1[i] += row_i(A) . y_1                                 */
/* ------------------------------------------------------------------ */
    xorl    %r15d, %r15d            /* i = 0                         */
.Li1:
    movq    %r15, %rax
    imulq   %rbx, %rax              /* i * n                         */
    leaq    (%r12,%rax,8), %r10     /* %r10 = row = A + i*n          */

    vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator 0                 */
    vxorpd  %ymm1, %ymm1, %ymm1     /* accumulator 1                 */
    xorl    %ebp, %ebp              /* j = 0                         */
    movq    %rbx, %r11
    andq    $-16, %r11              /* vector limit: n - (n % 16)    */
.Lv1:
    vmovupd (%r10,%rbp,8), %ymm2    /* ymm2 = A[i][j .. j+7]         */
    vmulpd  (%r13,%rbp,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovupd 64(%r10,%rbp,8), %ymm2  /* ymm2 = A[i][j+8 .. j+15]      */
    vmulpd  64(%r13,%rbp,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    addq    $16, %rbp
    cmpq    %r11, %rbp
    jb      .Lv1

    /* scalar tail: j = n - (n % 16) .. n-1 */
    vxorpd  %xmm4, %xmm4, %xmm4
.Lt1:
    cmpq    %rbx, %rbp
    jae     .Lt1d
    vmovsd  (%r10,%rbp,8), %xmm2
    vmulsd  (%r13,%rbp,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    incq    %rbp
    jmp     .Lt1
.Lt1d:
    /* horizontal reduction of the 16-lane partial sums */
    vaddpd          %ymm1, %ymm0, %ymm0
    vextractf128    $1, %ymm0, %xmm1
    vaddpd          %xmm1, %xmm0, %xmm0
    vhaddpd         %xmm0, %xmm0, %xmm0     /* lane0 = total         */
    vaddsd          %xmm4, %xmm0, %xmm0     /* + scalar tail sum     */
    vaddsd          (%rsi,%r15,8), %xmm0, %xmm0  /* + old x1[i]     */
    vmovsd          %xmm0, (%rsi,%r15,8)         /* x1[i] = result  */

    incq    %r15
    cmpq    %rbx, %r15
    jb      .Li1

/* ------------------------------------------------------------------ */
/* Second loop: x2[i] += A[j*n + i] * y_2[j]                           */
/* Restructured as j-outer / i-inner: for each fixed x2[i] the         */
/* contributions still arrive in ascending-j order, i.e. the exact     */
/* same sequence of floating point operations per element, while the   */
/* inner loop over i becomes contiguous and vectorizable.              */
/* ------------------------------------------------------------------ */
    xorl    %r15d, %r15d            /* j = 0                         */
.Li2:
    movq    %r15, %rax
    imulq   %rbx, %rax              /* j * n                         */
    leaq    (%r12,%rax,8), %r10     /* %r10 = row j of A             */
    vbroadcastsd (%r14,%r15,8), %ymm3 /* ymm3 = y_2[j] in all lanes  */

    xorl    %ebp, %ebp              /* i = 0                         */
    movq    %rbx, %r11
    andq    $-16, %r11              /* vector limit: n - (n % 16)    */
.Lv2:
    vmovupd (%r10,%rbp,8), %ymm2         /* A[j*n + i .. i+7]           */
    vmulpd  %ymm3, %ymm2, %ymm2          /* * y_2[j]                    */
    vaddpd  (%rdx,%rbp,8), %ymm2, %ymm2  /* + x2[i .. i+7]              */
    vmovupd %ymm2, (%rdx,%rbp,8)         /* store x2[i .. i+7]          */

    vmovupd 64(%r10,%rbp,8), %ymm2       /* A[j*n + i+8 .. i+15]        */
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  64(%rdx,%rbp,8), %ymm2, %ymm2
    vmovupd %ymm2, 64(%rdx,%rbp,8)

    addq    $16, %rbp
    cmpq    %r11, %rbp
    jb      .Lv2

    /* scalar tail: i = n - (n % 16) .. n-1 */
.Lt2:
    cmpq    %rbx, %rbp
    jae     .Lt2d
    vmovsd  (%r10,%rbp,8), %xmm1    /* A[j*n + i]                    */
    vmulsd  %xmm3, %xmm1, %xmm1     /* * y_2[j]  (lane 0 of ymm3)    */
    vaddsd  (%rdx,%rbp,8), %xmm1, %xmm1  /* + x2[i]                 */
    vmovsd  %xmm1, (%rdx,%rbp,8)
    incq    %rbp
    jmp     .Lt2
.Lt2d:
    incq    %r15
    cmpq    %rbx, %r15
    jb      .Li2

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
