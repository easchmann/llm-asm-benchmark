/* -------------------------------------------------------------------------
 * gemver  --  x86-64 (System V ABI), GNU assembler, AT&T syntax
 *
 *   void gemver(long n, double alpha, double beta, double *A,
 *               const double *u1, const double *v1, const double *u2,
 *               const double *v2, double *w, double *x,
 *               const double *y, const double *z);
 *
 *   1) A   = A + u1*v1' + u2*v2'          (n x n, row major)
 *   2) x   = x + beta*A'*y + z
 *   3) w   = w + alpha*A*x
 *
 * All three steps are executed in that order, each using the results of the
 * previous ones.  A, x and w are updated in place; u1,v1,u2,v2,y,z are
 * read only; no two arrays overlap; n >= 1.
 *
 * Registers:
 *   entry: rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = u1,
 *          rcx = v1, r8 = u2, r9 = v2, [rsp+8] = w, [rsp+16] = x,
 *          [rsp+24] = y, [rsp+32] = z   (the 4 stack args, after the
 *          return address at [rsp+0])
 *
 * ISA: SSE2 scalar/128-bit, AVX 256-bit (vmovupd/vmulpd/vaddpd/vbroadcastsd),
 *      AVX vextractf128.  No AVX-512, no FMA, no calls to other functions.
 * ------------------------------------------------------------------------- */

        .text
        .p2align 4
        .globl  gemver
        .type   gemver, @function
gemver:
        /* ------------------------- prologue -------------------------
         * rsp after this:
         *   [rsp+0]   alpha
         *   [rsp+8]   beta
         *   [rsp+16]  scratch
         *   [rsp+112] return address of caller (== old rsp)
         *   [rsp+120] w
         *   [rsp+128] x
         *   [rsp+136] y
         *   [rsp+144] z
         */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $64, %rsp

        vmovsd  %xmm0, (%rsp)              /* alpha                       */
        vmovsd  %xmm1, 8(%rsp)             /* beta                        */

        movq    %rdi, %rbx                 /* rbx = n                     */
        movq    %rsi, %r13                 /* r13 = A (row major, n x n)  */
        movq    %rdi, %rbp
        andq    $-4, %rbp                  /* rbp = n4 = n & ~3           */
        movq    %rdi, %r12
        andq    $3, %r12                   /* r12 = rem = n & 3           */
        movq    %rdi, %r10
        shlq    $3, %r10                   /* r10 = row stride = 8*n      */

        /* =================================================================
         * PASS 1 :  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
         * =================================================================
         * rdx = u1, rcx = v1, r8 = u2, r9 = v2 (kept for the whole pass)
         * rsi = A row pointer (walks over rows), rdi = i, r11 = j
         * ymm8 = u1[i] (broadcast), ymm9 = u2[i] (broadcast)
         */
        movq    %r13, %rsi
        xorq    %rdi, %rdi                 /* i = 0                       */

.Lp1_row:
        vbroadcastsd (%rdx,%rdi,8), %ymm8  /* ymm8 = u1[i] * (1,1,1,1)    */
        vbroadcastsd (%r8,%rdi,8), %ymm9   /* ymm9 = u2[i] * (1,1,1,1)    */

        xorq    %r11, %r11                 /* j = 0                       */
        cmpq    %rbp, %r11
        jae     .Lp1_tail

.Lp1_vec:                                  /* 4 elements per iteration    */
        vmovupd (%rsi,%r11,8), %ymm0       /* A[i][j..j+3]                */
        vmovupd (%rcx,%r11,8), %ymm1       /* v1[j..j+3]                  */
        vmulpd  %ymm1, %ymm8, %ymm4        /* u1[i]*v1[j..]               */
        vaddpd  %ymm4, %ymm0, %ymm0        /* A + u1*v1                   */
        vmovupd (%r9,%r11,8), %ymm2        /* v2[j..j+3]                  */
        vmulpd  %ymm2, %ymm9, %ymm4        /* u2[i]*v2[j..]               */
        vaddpd  %ymm4, %ymm0, %ymm0        /* + u2*v2                     */
        vmovupd %ymm0, (%rsi,%r11,8)
        addq    $4, %r11
        cmpq    %rbp, %r11
        jb      .Lp1_vec

.Lp1_tail:
        cmpq    $2, %r12                   /* >= 2 elements left?         */
        jb      .Lp1_one
        vmovupd (%rsi,%r11,8), %xmm0
        vmovupd (%rcx,%r11,8), %xmm1
        vmulpd  %xmm1, %xmm8, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0
        vmovupd (%r9,%r11,8), %xmm2
        vmulpd  %xmm2, %xmm9, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0
        vmovupd %xmm0, (%rsi,%r11,8)
        addq    $2, %r11

.Lp1_one:
        testq   $1, %r12                   /* one element left?           */
        jz      .Lp1_next
        vmovsd  (%rsi,%r11,8), %xmm0
        vmulsd  (%rcx,%r11,8), %xmm8, %xmm4    /* u1[i]*v1[j]             */
        vaddsd  %xmm4, %xmm0, %xmm0
        vmulsd  (%r9,%r11,8), %xmm9, %xmm4     /* u2[i]*v2[j]             */
        vaddsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%r11,8)

.Lp1_next:
        addq    %r10, %rsi                 /* next row                    */
        incq    %rdi
        cmpq    %rbx, %rdi
        jb      .Lp1_row

        /* =================================================================
         * PASS 2 :  x[j] += beta * sum_i A[i][j]*y[i]   (row wise SAXPY),
         *           then x[j] += z[j]
         * The additions to x[j] happen for i = 0,1,2,... in this order, so
         * they occur in exactly the same order as the reference column loop.
         * =================================================================
         * r14 = x, r15 = y, rsi = z (taken over later), rdi = i, r11 = j
         * ymm7 = beta, ymm6 = y[i]
         */
        movq    128(%rsp), %r14            /* x                           */
        movq    136(%rsp), %r15            /* y                           */
        vbroadcastsd 8(%rsp), %ymm7        /* ymm7 = beta                 */

        movq    %r13, %rsi                 /* A row pointer               */
        xorq    %rdi, %rdi
.Lp2_row:
        vbroadcastsd (%r15,%rdi,8), %ymm6  /* ymm6 = y[i]                 */

        xorq    %r11, %r11
        cmpq    %rbp, %r11
        jae     .Lp2_tail

.Lp2_vec:
        vmovupd (%rsi,%r11,8), %ymm0       /* A[i][j..j+3]                */
        vmulpd  %ymm7, %ymm0, %ymm0        /* beta*A[i][..]               */
        vmulpd  %ymm6, %ymm0, %ymm0        /* (beta*A)*y[i]               */
        vmovupd (%r14,%r11,8), %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%r14,%r11,8)
        addq    $4, %r11
        cmpq    %rbp, %r11
        jb      .Lp2_vec

.Lp2_tail:
        cmpq    $2, %r12
        jb      .Lp2_one
        vmovupd (%rsi,%r11,8), %xmm0
        vmulpd  %xmm7, %xmm0, %xmm0
        vmulpd  %xmm6, %xmm0, %xmm0
        vmovupd (%r14,%r11,8), %xmm1
        vaddpd  %xmm0, %xmm1, %xmm1
        vmovupd %xmm1, (%r14,%r11,8)
        addq    $2, %r11

.Lp2_one:
        testq   $1, %r12
        jz      .Lp2_next
        vmovsd  (%rsi,%r11,8), %xmm0
        vmulsd  %xmm7, %xmm0, %xmm0        /* beta*A[i][j]                */
        vmulsd  %xmm6, %xmm0, %xmm0        /* *(y[i])                     */
        vmovsd  (%r14,%r11,8), %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r14,%r11,8)

.Lp2_next:
        addq    %r10, %rsi
        incq    %rdi
        cmpq    %rbx, %rdi
        jb      .Lp2_row

        /* ---- x += z ----------------------------------------------- */
        movq    144(%rsp), %rsi            /* rsi = z (r14 still = x)     */
        xorq    %r11, %r11
        cmpq    %rbp, %r11
        jae     .Lxz_tail

.Lxz_vec:
        vmovupd (%r14,%r11,8), %ymm0
        vmovupd (%rsi,%r11,8), %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%r14,%r11,8)
        addq    $4, %r11
        cmpq    %rbp, %r11
        jb      .Lxz_vec

.Lxz_tail:
        cmpq    $2, %r12
        jb      .Lxz_one
        vmovupd (%r14,%r11,8), %xmm0
        vmovupd (%rsi,%r11,8), %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vmovupd %xmm0, (%r14,%r11,8)
        addq    $2, %r11

.Lxz_one:
        testq   $1, %r12
        jz      .Lp3
        vmovsd  (%r14,%r11,8), %xmm0
        vaddsd  (%rsi,%r11,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r14,%r11,8)

        /* =================================================================
         * PASS 3 :  w[i] += alpha * sum_j A[i][j]*x[j]
         * Row wise dot product, 16-way unrolled with 4 independent lane
         * accumulators, then a 4-wide, a 2-wide and a scalar tail.
         * =================================================================
         * r15 = w, r14 = x, rsi = A row, rdi = i, r11 = j, r8 = n & ~15
         */
.Lp3:
        movq    120(%rsp), %r15            /* w                           */
        movq    %rbx, %r8
        andq    $-16, %r8                  /* n16 = n & ~15               */
        movq    %r13, %rsi
        xorq    %rdi, %rdi

.Lp3_row:
        vxorpd  %ymm0, %ymm0, %ymm0        /* 4 lane accumulators         */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        xorq    %r11, %r11
        cmpq    %r8, %r11
        jae     .Lp3_vec4

.Lp3_vec16:                                /* 16 elements per iteration   */
        vmovupd (%rsi,%r11,8), %ymm4
        vmulpd  (%r14,%r11,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%rsi,%r11,8), %ymm4
        vmulpd  32(%r14,%r11,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        vmovupd 64(%rsi,%r11,8), %ymm4
        vmulpd  64(%r14,%r11,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        vmovupd 96(%rsi,%r11,8), %ymm4
        vmulpd  96(%r14,%r11,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3

        addq    $16, %r11
        cmpq    %r8, %r11
        jb      .Lp3_vec16

.Lp3_vec4:                                 /* 4-wide remainder            */
        cmpq    %rbp, %r11
        jae     .Lp3_tail
.Lp3_vec4_loop:
        vmovupd (%rsi,%r11,8), %ymm4
        vmulpd  (%r14,%r11,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    $4, %r11
        cmpq    %rbp, %r11
        jb      .Lp3_vec4_loop

.Lp3_tail:                                 /* 2 wide + scalar remainder   */
        vxorpd  %xmm6, %xmm6, %xmm6
        vxorpd  %xmm7, %xmm7, %xmm7
        cmpq    $2, %r12
        jb      .Lp3_one
        vmovupd (%rsi,%r11,8), %xmm4
        vmulpd  (%r14,%r11,8), %xmm4, %xmm4
        vaddpd  %xmm4, %xmm6, %xmm6
        addq    $2, %r11

.Lp3_one:
        testq   $1, %r12
        jz      .Lp3_red
        vmovsd  (%rsi,%r11,8), %xmm4
        vmulsd  (%r14,%r11,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm7, %xmm7

.Lp3_red:
        /* horizontal reduction of ymm0..ymm3 into xmm0[0]                */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0        /* [a0+a2 , a1+a3]             */
        vshufpd $1, %xmm0, %xmm0, %xmm1    /* swap the two doubles        */
        vaddsd  %xmm1, %xmm0, %xmm0        /* xmm0[0] = full dot product  */

        /* add the 2-wide and scalar tail contributions                    */
        vshufpd $1, %xmm6, %xmm6, %xmm5
        vaddsd  %xmm5, %xmm6, %xmm6
        vaddsd  %xmm7, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm0, %xmm0        /* total = sum_j A[i][j]*x[j]  */

        vmulsd  (%rsp), %xmm0, %xmm0       /* alpha * total               */
        vmovsd  (%r15,%rdi,8), %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1        /* w[i] +=                      */
        vmovsd  %xmm1, (%r15,%rdi,8)

        addq    %r10, %rsi
        incq    %rdi
        cmpq    %rbx, %rdi
        jb      .Lp3_row

        /* ------------------------- epilogue ------------------------- */
        vzeroupper
        addq    $64, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
