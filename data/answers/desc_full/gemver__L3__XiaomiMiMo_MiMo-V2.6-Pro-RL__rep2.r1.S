/* gemver - x86-64 (SSE2/AVX/AVX2) implementation
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 * SysV AMD64 call: rdi = n, xmm0 = alpha, xmm1 = beta,
 *   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2,
 *   8(%rsp) = w, 16(%rsp) = x, 24(%rsp) = y, 32(%rsp) = z  (on entry)
 *
 * A is row-major n x n, element (i,j) is A[i*n + j].
 *
 *   1) A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
 *   2) x[j]    = x[j] + beta * A[i][j] * y[i]
 *   3) x[i]    = x[i] + z[i]
 *   4) w[i]    = w[i] + alpha * A[i][j] * x[j]
 */

        .text
        .globl  gemver
        .type   gemver, @function

gemver:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* rsp now points 48 bytes below entry rsp:
             0x30(%rsp) return address, 0x38 = w, 0x40 = x,
             0x48 = y, 0x50 = z                                     */

        vbroadcastsd    %xmm0, %ymm12           /* ymm12 = alpha*4   */
        vbroadcastsd    %xmm1, %ymm13           /* ymm13 = beta *4   */

        movq    %rdi, %r15                      /* r15 = n           */
        leaq    (,%rdi,8), %r14                 /* r14 = 8*n stride  */

        /* ============================================================
         * 1) A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
         * ========================================================== */
        movq    %rsi, %rbx                      /* rbx = A row ptr   */
        movq    %rdx, %rbp                      /* rbp = u1          */
        movq    %r8,  %r13                      /* r13 = u2          */
        movq    %r15, %r12                      /* r12 = rows left   */

.Lrow1:
        vbroadcastsd    (%rbp), %ymm14          /* u1[i]             */
        vbroadcastsd    (%r13), %ymm15          /* u2[i]             */
        movq    %rcx, %r10                      /* r10 = v1          */
        movq    %r9,  %r11                      /* r11 = v2          */
        movq    %rbx, %rax                      /* rax = A[i][j]     */
        movq    %r15, %rdi                      /* rdi = cols left   */
        cmpq    $4, %rdi
        jb      .Ltail1

.Lvec1:
        vmovupd (%r10), %ymm0                   /* v1[j..j+3]        */
        vmulpd  %ymm14, %ymm0, %ymm0            /* u1[i]*v1[j]       */
        vmovupd (%rax), %ymm2                   /* A[i][j..j+3]      */
        vaddpd  %ymm0, %ymm2, %ymm2             /* A + u1v1          */
        vmovupd (%r11), %ymm1                   /* v2[j..j+3]        */
        vmulpd  %ymm15, %ymm1, %ymm1            /* u2[i]*v2[j]       */
        vaddpd  %ymm1, %ymm2, %ymm2             /* (A+u1v1) + u2v2   */
        vmovupd %ymm2, (%rax)
        addq    $32, %r10
        addq    $32, %r11
        addq    $32, %rax
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lvec1

.Ltail1:
        testq   %rdi, %rdi
        jz      .Lrow1_next

.Ltail1_loop:
        vmovsd  (%r10), %xmm0
        vmulsd  %xmm14, %xmm0, %xmm0
        vmovsd  (%rax), %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  (%r11), %xmm1
        vmulsd  %xmm15, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rax)
        addq    $8, %r10
        addq    $8, %r11
        addq    $8, %rax
        decq    %rdi
        jnz     .Ltail1_loop

.Lrow1_next:
        addq    %r14, %rbx                      /* next row of A     */
        addq    $8, %rbp                        /* u1++              */
        addq    $8, %r13                        /* u2++              */
        decq    %r12
        jnz     .Lrow1

        /* ============================================================
         * 2) x[j] += beta * A[i][j] * y[i]
         * ========================================================== */
        movq    %rsi, %rbx                      /* rbx = A row ptr   */
        movq    0x48(%rsp), %r11                /* r11 = y           */
        movq    %r15, %r12                      /* rows left         */

.Lrow2:
        vbroadcastsd    (%r11), %ymm14          /* y[i]              */
        movq    0x40(%rsp), %r10                /* r10 = x (row)     */
        movq    %rbx, %rax                      /* rax = A[i][j]     */
        movq    %r15, %rdi
        cmpq    $4, %rdi
        jb      .Ltail2

.Lvec2:
        vmovupd (%rax), %ymm0
        vmulpd  %ymm13, %ymm0, %ymm0            /* beta * A[i][j]    */
        vmulpd  %ymm14, %ymm0, %ymm0            /*        * y[i]     */
        vmovupd (%r10), %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%r10)
        addq    $32, %rax
        addq    $32, %r10
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lvec2

.Ltail2:
        testq   %rdi, %rdi
        jz      .Lrow2_next

.Ltail2_loop:
        vmovsd  (%rax), %xmm0
        vmulsd  %xmm13, %xmm0, %xmm0            /* beta * A[i][j]    */
        vmulsd  %xmm14, %xmm0, %xmm0            /*        * y[i]     */
        vmovsd  (%r10), %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r10)
        addq    $8, %rax
        addq    $8, %r10
        decq    %rdi
        jnz     .Ltail2_loop

.Lrow2_next:
        addq    %r14, %rbx                      /* next row of A     */
        addq    $8, %r11                        /* y++               */
        decq    %r12
        jnz     .Lrow2

        /* ============================================================
         * 3) x[i] += z[i]
         * ========================================================== */
        movq    0x40(%rsp), %r10                /* x                 */
        movq    0x50(%rsp), %r11                /* z                 */
        movq    %r15, %rdi
        cmpq    $4, %rdi
        jb      .Ltail3

.Lvec3:
        vmovupd (%r10), %ymm0
        vaddpd  (%r11), %ymm0, %ymm0
        vmovupd %ymm0, (%r10)
        addq    $32, %r10
        addq    $32, %r11
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lvec3

.Ltail3:
        testq   %rdi, %rdi
        jz      .Lstage4

.Ltail3_loop:
        vmovsd  (%r10), %xmm0
        vaddsd  (%r11), %xmm0, %xmm0
        vmovsd  %xmm0, (%r10)
        addq    $8, %r10
        addq    $8, %r11
        decq    %rdi
        jnz     .Ltail3_loop

        /* ============================================================
         * 4) w[i] += alpha * A[i][j] * x[j]
         *    Accumulated in j order exactly as the reference does.
         * ========================================================== */
.Lstage4:
        movq    %rsi, %rbx                      /* rbx = A row ptr   */
        movq    0x38(%rsp), %rbp                /* rbp = w           */
        movq    0x40(%rsp), %r10                /* r10 = x base      */
        movq    %r15, %r12

.Lrow4:
        vmovsd  (%rbp), %xmm3                   /* acc = w[i]        */
        movq    %rbx, %rdx                      /* A[i][j]           */
        movq    %r10, %rax                      /* x[j]              */
        movq    %r15, %rdi

.Lcol4:
        vmovsd  (%rdx), %xmm0                   /* A[i][j]           */
        vmulsd  %xmm12, %xmm0, %xmm0            /* alpha * A[i][j]   */
        vmulsd  (%rax), %xmm0, %xmm0            /*        * x[j]     */
        vaddsd  %xmm0, %xmm3, %xmm3             /* acc += ...        */
        addq    $8, %rdx
        addq    $8, %rax
        decq    %rdi
        jnz     .Lcol4

        vmovsd  %xmm3, (%rbp)                   /* w[i] = acc        */
        addq    %r14, %rbx
        addq    $8, %rbp
        decq    %r12
        jnz     .Lrow4

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
