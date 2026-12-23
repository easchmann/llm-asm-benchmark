/* gemver - x86-64 (AVX/AVX2) implementation
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 * A is row-major n x n (element (i,j) is A[i*n + j]).
 *
 *   1) A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 *   2) x       += beta * A^T * y          (x[j] += beta*A[i][j]*y[i])
 *   3) x       += z
 *   4) w       += alpha * A * x           (w[i] += alpha*A[i][j]*x[j])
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

        /* stack layout at this point:
             0x00 r15, 0x08 r14, 0x10 r13, 0x18 r12, 0x20 rbx, 0x28 rbp,
             0x30 return address, 0x38 w, 0x40 x, 0x48 y, 0x50 z          */

        vbroadcastsd    %xmm0, %ymm12           /* ymm12 = [alpha]*4     */
        vbroadcastsd    %xmm1, %ymm13           /* ymm13 = [beta ]*4     */

        movq    %rdi, %r15                      /* r15 = n               */
        leaq    (,%rdi,8), %r13                 /* r13 = 8*n (row stride)*/

        /* -------------------------------------------------------------
         * 1) A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
         * ----------------------------------------------------------- */
        movq    %rsi, %rbx                      /* rbx = A row pointer   */
        movq    %rdx, %rbp                      /* rbp = u1 pointer      */
        movq    %r8,  %r14                      /* r14 = u2 pointer      */
        movq    %r15, %r12                      /* r12 = rows left       */

.Lrow1:
        vbroadcastsd    (%rbp), %ymm15          /* u1[i]                 */
        vbroadcastsd    (%r14), %ymm14          /* u2[i]                 */
        movq    %r15, %rdi
        cmpq    $4, %rdi
        jb      .Ltail1_setup

.Lvec1:
        vmovupd (%rdx), %ymm0                   /* v1[j..j+3]            */
        vmovupd (%rcx), %ymm1                   /* v2[j..j+3]            */
        vmulpd  %ymm15, %ymm0, %ymm0            /* u1[i]*v1[j]           */
        vmulpd  %ymm14, %ymm1, %ymm1            /* u2[i]*v2[j]           */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%rbx), %ymm2
        vaddpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm2, (%rbx)
        addq    $32, %rdx
        addq    $32, %rcx
        addq    $32, %rbx
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lvec1

.Ltail1_setup:
        testq   %rdi, %rdi
        jz      .Lrow1_done

.Ltail1:
        vmovsd  (%rdx), %xmm0
        vmovsd  (%rcx), %xmm1
        vmulsd  %xmm15, %xmm0, %xmm0
        vmulsd  %xmm14, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rbx), %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rbx)
        addq    $8, %rdx
        addq    $8, %rcx
        addq    $8, %rbx
        decq    %rdi
        jnz     .Ltail1

.Lrow1_done:
        subq    %r13, %rdx                      /* v1 back to its base   */
        subq    %r13, %rcx                      /* v2 back to its base   */
        addq    $8, %rbp                        /* u1++                  */
        addq    $8, %r14                        /* u2++                  */
        decq    %r12
        jnz     .Lrow1

        /* -------------------------------------------------------------
         * 2) x[j] += beta * A[i][j] * y[i]     (x += beta*A^T*y)
         * ----------------------------------------------------------- */
        movq    %rsi, %rbx                      /* rbx = A row pointer   */
        movq    0x40(%rsp), %r14                /* r14 = x pointer       */
        movq    0x48(%rsp), %rbp                /* rbp = y pointer       */
        movq    %r15, %r12

.Lrow2:
        vbroadcastsd    (%rbp), %ymm14          /* y[i]                  */
        movq    %r15, %rdi
        cmpq    $4, %rdi
        jb      .Ltail2_setup

.Lvec2:
        vmovupd (%rbx), %ymm0
        vmulpd  %ymm13, %ymm0, %ymm0            /* beta * A[i][j]        */
        vmulpd  %ymm14, %ymm0, %ymm0            /*        * y[i]         */
        vmovupd (%r14), %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%r14)
        addq    $32, %rbx
        addq    $32, %r14
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lvec2

.Ltail2_setup:
        testq   %rdi, %rdi
        jz      .Lrow2_done

.Ltail2:
        vmovsd  (%rbx), %xmm0
        vmulsd  %xmm13, %xmm0, %xmm2            /* beta * A[i][j]        */
        vmulsd  %xmm14, %xmm2, %xmm2            /*        * y[i]         */
        vmovsd  (%r14), %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%r14)
        addq    $8, %rbx
        addq    $8, %r14
        decq    %rdi
        jnz     .Ltail2

.Lrow2_done:
        subq    %r13, %r14                      /* x back to its base    */
        addq    $8, %rbp                        /* y++                   */
        decq    %r12
        jnz     .Lrow2

        /* -------------------------------------------------------------
         * 3) x[i] += z[i]
         * ----------------------------------------------------------- */
        movq    0x40(%rsp), %r14                /* x pointer             */
        movq    0x50(%rsp), %rbx                /* z pointer             */
        movq    %r15, %rdi
        cmpq    $4, %rdi
        jb      .Ltail3_setup

.Lvec3:
        vmovupd (%r14), %ymm0
        vaddpd  (%rbx), %ymm0, %ymm0
        vmovupd %ymm0, (%r14)
        addq    $32, %r14
        addq    $32, %rbx
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lvec3

.Ltail3_setup:
        testq   %rdi, %rdi
        jz      .Ldone3

.Ltail3:
        vmovsd  (%r14), %xmm0
        vaddsd  (%rbx), %xmm0, %xmm0
        vmovsd  %xmm0, (%r14)
        addq    $8, %r14
        addq    $8, %rbx
        decq    %rdi
        jnz     .Ltail3

.Ldone3:

        /* -------------------------------------------------------------
         * 4) w[i] += alpha * A[i][j] * x[j]   (accumulates in j order)
         * ----------------------------------------------------------- */
        movq    %rsi, %r14                      /* r14 = A row pointer   */
        movq    0x40(%rsp), %rax                /* rax = x base           */
        movq    0x38(%rsp), %rbx                /* rbx = w pointer        */
        movq    %r15, %r12

.Lrow4:
        vmovsd  (%rbx), %xmm3                   /* acc = w[i]             */
        movq    %rax, %rcx                      /* x pointer for this row */
        movq    %r15, %rdi

.Lj4:
        vmovsd  (%r14), %xmm0                   /* A[i][j]                */
        vmulsd  %xmm12, %xmm0, %xmm0            /* alpha * A[i][j]        */
        vmulsd  (%rcx), %xmm0, %xmm0            /*        * x[j]          */
        vaddsd  %xmm0, %xmm3, %xmm3             /* acc += ...             */
        addq    $8, %r14
        addq    $8, %rcx
        decq    %rdi
        jnz     .Lj4

        vmovsd  %xmm3, (%rbx)                   /* w[i] = acc             */
        addq    $8, %rbx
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
