        .text
        .globl  gemver
        .type   gemver, @function

/* 
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 *   rdi = n          xmm0 = alpha   xmm1 = beta
 *   rsi = A          rdx = u1       rcx = v1
 *   r8  = u2         r9  = v2
 *   40(%rsp) = w     48(%rsp) = x   56(%rsp) = y   64(%rsp) = z
 *
 *   rbx = n >> 2   (4-column blocks per row)
 *   rbp = n & 3    (tail columns per row)
 *   r12 = running pointer into A (rows are contiguous)
 *   r13 = rows remaining in the current pass
 *   ymm13 = alpha broadcast, ymm14 = beta broadcast
 */

gemver:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13

        /* alpha and beta in all 4 lanes (AVX2 vbroadcastsd reg form) */
        vbroadcastsd %xmm0, %ymm13
        vbroadcastsd %xmm1, %ymm14

        movq    %rdi, %rbx
        shrq    $2, %rbx                    /* rbx = n >> 2 */
        movq    %rdi, %rbp
        andq    $3, %rbp                    /* rbp = n & 3  */

/* =================================================================
 * PASS 1 :  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 * ================================================================= */
        movq    %rsi, %r12                  /* pA = A          */
        movq    %rdi, %r13                  /* rows = n        */

.Lp1_row:
        movq    %rcx, %r10                  /* pv1 = v1        */
        movq    %r9,  %r11                  /* pv2 = v2        */
        movq    %rbx, %rax                  /* blocks left     */
        vbroadcastsd (%rdx), %ymm5          /* s1 = u1[i]      */
        vbroadcastsd (%r8),  %ymm6          /* s2 = u2[i]      */
        testq   %rax, %rax
        jz      .Lp1_tail

.Lp1_vec:
        vmovupd (%r12), %ymm4               /* A[i][j..j+3]    */
        vmovupd (%r10), %ymm7               /* v1[j..j+3]      */
        vmulpd  %ymm5, %ymm7, %ymm7         /* s1 * v1[j..]    */
        vaddpd  %ymm4, %ymm7, %ymm4
        vmovupd (%r11), %ymm7               /* v2[j..j+3]      */
        vmulpd  %ymm6, %ymm7, %ymm7         /* s2 * v2[j..]    */
        vaddpd  %ymm4, %ymm7, %ymm4
        vmovupd %ymm4, (%r12)
        addq    $32, %r12
        addq    $32, %r10
        addq    $32, %r11
        decq    %rax
        jnz     .Lp1_vec

.Lp1_tail:
        movq    %rbp, %rax                  /* n & 3 scalar columns */
        testq   %rax, %rax
        jz      .Lp1_next

.Lp1_tail_loop:
        vmovsd  (%r12), %xmm4               /* A[i][j]         */
        vmovsd  (%r10), %xmm7               /* v1[j]           */
        vmulsd  %xmm5, %xmm7, %xmm7         /* u1[i]*v1[j]     */
        vaddsd  %xmm4, %xmm7, %xmm4
        vmovsd  (%r11), %xmm7               /* v2[j]           */
        vmulsd  %xmm6, %xmm7, %xmm7         /* u2[i]*v2[j]     */
        vaddsd  %xmm4, %xmm7, %xmm4
        vmovsd  %xmm4, (%r12)
        addq    $8, %r12
        addq    $8, %r10
        addq    $8, %r11
        decq    %rax
        jnz     .Lp1_tail_loop

.Lp1_next:
        addq    $8, %rdx                    /* u1++            */
        addq    $8, %r8                     /* u2++            */
        decq    %r13
        jnz     .Lp1_row

/* =================================================================
 * PASS 2 :  x[j] += beta*y[i]*A[i][j]
 * ================================================================= */
        movq    %rsi, %r12                  /* pA = A          */
        movq    56(%rsp), %rdx              /* y               */
        movq    48(%rsp), %rcx              /* x (base)        */
        movq    64(%rsp), %r8               /* z (base)        */
        movq    %rdi, %r13

.Lp2_row:
        vbroadcastsd (%rdx), %ymm0          /* y[i]            */
        vmulpd  %ymm14, %ymm0, %ymm0        /* t = beta*y[i]   */
        movq    %rcx, %r10                  /* px = x          */
        movq    %rbx, %rax
        testq   %rax, %rax
        jz      .Lp2_tail

.Lp2_vec:
        vmovupd (%r10), %ymm1               /* x[j..j+3]       */
        vmovupd (%r12), %ymm2               /* A[i][j..j+3]    */
        vmulpd  %ymm0, %ymm2, %ymm2         /* t * A[i][j..]   */
        vaddpd  %ymm1, %ymm2, %ymm1
        vmovupd %ymm1, (%r10)
        addq    $32, %r12
        addq    $32, %r10
        decq    %rax
        jnz     .Lp2_vec

.Lp2_tail:
        movq    %rbp, %rax
        testq   %rax, %rax
        jz      .Lp2_next

.Lp2_tail_loop:
        vmovsd  (%r10), %xmm1               /* x[j]            */
        vmovsd  (%r12), %xmm2               /* A[i][j]         */
        vmulsd  %xmm0, %xmm2, %xmm2         /* t * A[i][j]     */
        vaddsd  %xmm1, %xmm2, %xmm1
        vmovsd  %xmm1, (%r10)
        addq    $8, %r10
        addq    $8, %r12
        decq    %rax
        jnz     .Lp2_tail_loop

.Lp2_next:
        addq    $8, %rdx                    /* y++             */
        decq    %r13
        jnz     .Lp2_row

/* ---- sub-pass: x[j] += z[j] --------------------------------------- */
        movq    48(%rsp), %r12              /* px = x          */
        movq    %r8, %r11                   /* pz = z          */
        movq    %rbx, %rax
        testq   %rax, %rax
        jz      .Lxz_tail

.Lxz_vec:
        vmovupd (%r12), %ymm1
        vmovupd (%r11), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm1
        vmovupd %ymm1, (%r12)
        addq    $32, %r12
        addq    $32, %r11
        decq    %rax
        jnz     .Lxz_vec

.Lxz_tail:
        movq    %rbp, %rax
        testq   %rax, %rax
        jz      .Lp3_start

.Lxz_tail_loop:
        vmovsd  (%r12), %xmm1
        vmovsd  (%r11), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm1
        vmovsd  %xmm1, (%r12)
        addq    $8, %r12
        addq    $8, %r11
        decq    %rax
        jnz     .Lxz_tail_loop

/* =================================================================
 * PASS 3 :  w[i] += alpha * sum_j A[i][j]*x[j]
 * ================================================================= */
.Lp3_start:
        movq    40(%rsp), %r8               /* w               */
        movq    48(%rsp), %rcx              /* x (base)        */
        movq    %rsi, %r12                  /* pA = A          */
        movq    %rdi, %r13

.Lp3_row:
        vxorpd  %ymm0, %ymm0, %ymm0         /* vector accumulator */
        vxorpd  %ymm3, %ymm3, %ymm3         /* scalar tail accumulator */
        movq    %rcx, %r10                  /* px = x          */
        movq    %rbx, %rax
        testq   %rax, %rax
        jz      .Lp3_tail

.Lp3_vec:
        vmovupd (%r12), %ymm1               /* A[i][j..j+3]    */
        vmovupd (%r10), %ymm2               /* x[j..j+3]       */
        vmulpd  %ymm1, %ymm2, %ymm1         /* A * x           */
        vaddpd  %ymm0, %ymm1, %ymm0         /* accumulate      */
        addq    $32, %r12
        addq    $32, %r10
        decq    %rax
        jnz     .Lp3_vec

.Lp3_tail:
        movq    %rbp, %rax
        testq   %rax, %rax
        jz      .Lp3_reduce

.Lp3_tail_loop:
        vmovsd  (%r12), %xmm1
        vmovsd  (%r10), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm1         /* A[i][j]*x[j]    */
        vaddsd  %xmm3, %xmm1, %xmm3         /* scalar accumulator */
        addq    $8, %r12
        addq    $8, %r10
        decq    %rax
        jnz     .Lp3_tail_loop

.Lp3_reduce:
        /* horizontal sum of the 4 vector lanes */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm0, %xmm1, %xmm1         /* [a0+a2, a1+a3]  */
        vhaddpd %xmm1, %xmm1, %xmm1         /* lane0 = total   */
        vaddsd  %xmm1, %xmm3, %xmm1         /* + tail terms    */
        vmulsd  %xmm13, %xmm1, %xmm1        /* alpha * sum     */
        vmovsd  (%r8), %xmm2                /* w[i]            */
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%r8)
        addq    $8, %r8
        decq    %r13
        jnz     .Lp3_row

/* =================================================================
 * Epilogue
 * ================================================================= */
        vzeroupper
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemver, .-gemver
        .section        .note.GNU-stack,"",@progbits
