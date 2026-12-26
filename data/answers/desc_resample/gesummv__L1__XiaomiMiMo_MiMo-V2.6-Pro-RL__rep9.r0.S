/* gesummv.S
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64 ABI arguments:
 *      rdi  = n
 *      xmm0 = alpha, xmm1 = beta
 *      rsi  = A  (n x n, row major)
 *      rdx  = B  (n x n, row major)
 *      rcx  = tmp  (n elements)
 *      r8   = x    (n elements)
 *      r9   = y    (n elements, output)
 *
 * For every row i:
 *      tmp[i] = sum_j A[i][j] * x[j]
 *      y[i]   = alpha * tmp[i] + beta * sum_j B[i][j] * x[j]
 *
 * Implementation notes:
 *   - the inner dot products are evaluated 8 columns at a time with AVX
 *     (4 doubles per ymm), two accumulator vectors per matrix so that the
 *     two independent multiply/accumulate chains are kept apart;
 *   - the remaining (n % 8) columns are accumulated scalarly, in order;
 *   - alpha/beta live in xmm0/xmm1 and those registers (ymm0/ymm1) are never
 *     written, so the scalar mix at the end needs no extra copies;
 *   - only SSE2/AVX/AVX2 instructions are used (no AVX-512, no FMA, no calls).
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        push    %rbx                     /* callee saved, used as scratch   */

        lea     (,%rdi,8), %r10          /* row stride in bytes = n*8       */
        mov     %rdi, %rax               /* number of rows still to do      */

.Lrow:
        mov     %rdi, %rbx               /* columns left in this row        */
        mov     %r8,  %r11               /* x pointer restarted every row   */

        /* ---- zero all accumulators ------------------------------------ */
        vxorpd  %ymm8,  %ymm8,  %ymm8    /* A accumulator, cols 0..3        */
        vxorpd  %ymm9,  %ymm9,  %ymm9    /* A accumulator, cols 4..7        */
        vxorpd  %ymm10, %ymm10, %ymm10   /* B accumulator, cols 0..3        */
        vxorpd  %ymm11, %ymm11, %ymm11   /* B accumulator, cols 4..7        */
        vxorpd  %xmm13, %xmm13, %xmm13   /* A accumulator, scalar tail      */
        vxorpd  %xmm14, %xmm14, %xmm14   /* B accumulator, scalar tail      */

        cmp     $8, %rbx
        jb      .Ltail

        /* ---- vector part: 8 columns per iteration --------------------- */
        .p2align 4
.Lvec:
        vmovupd (%r11),       %ymm2      /* x[j..j+3]                       */
        vmovupd 32(%r11),     %ymm3      /* x[j+4..j+7]                     */
        vmovupd (%rsi),       %ymm4      /* A[i][j..j+3]                    */
        vmovupd 32(%rsi),     %ymm5      /* A[i][j+4..j+7]                  */
        vmovupd (%rdx),       %ymm6      /* B[i][j..j+3]                    */
        vmovupd 32(%rdx),     %ymm7      /* B[i][j+4..j+7]                  */

        vmulpd  %ymm4, %ymm2, %ymm12
        vaddpd  %ymm12, %ymm8, %ymm8     /* A acc0 += A0 * x0               */
        vmulpd  %ymm5, %ymm3, %ymm12
        vaddpd  %ymm12, %ymm9, %ymm9     /* A acc1 += A1 * x1               */

        vmulpd  %ymm6, %ymm2, %ymm12
        vaddpd  %ymm12, %ymm10, %ymm10   /* B acc0 += B0 * x0               */
        vmulpd  %ymm7, %ymm3, %ymm12
        vaddpd  %ymm12, %ymm11, %ymm11   /* B acc1 += B1 * x1               */

        add     $64, %r11
        add     $64, %rsi
        add     $64, %rdx
        sub     $8,  %rbx
        cmp     $8,  %rbx
        jae     .Lvec

        /* ---- scalar tail: n % 8 columns, accumulated in order --------- */
.Ltail:
        test    %rbx, %rbx
        jz      .Lreduce

.Lscalar:
        vmovsd  (%rsi), %xmm2            /* A[i][j]                         */
        vmovsd  (%rdx), %xmm3            /* B[i][j]                         */
        vmovsd  (%r11), %xmm4            /* x[j]                            */

        vmulsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm13, %xmm13    /* a tail += A[i][j] * x[j]        */
        vmulsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm14, %xmm14    /* b tail += B[i][j] * x[j]        */

        add     $8, %rsi
        add     $8, %rdx
        add     $8, %r11
        dec     %rbx
        jnz     .Lscalar

        /* ---- horizontal reductions ------------------------------------ */
.Lreduce:
        vaddpd  %ymm9, %ymm8, %ymm8
        vextractf128 $1, %ymm8, %xmm2
        vaddpd  %xmm2, %xmm8, %xmm8
        vhaddpd %xmm8, %xmm8, %xmm8
        vaddsd  %xmm13, %xmm8, %xmm8     /* xmm8 = tmp[i]                   */
        vmovsd  %xmm8, (%rcx)            /* tmp[i] = ...                    */

        vaddpd  %ymm11, %ymm10, %ymm10
        vextractf128 $1, %ymm10, %xmm2
        vaddpd  %xmm2, %xmm10, %xmm10
        vhaddpd %xmm10, %xmm10, %xmm10
        vaddsd  %xmm14, %xmm10, %xmm10   /* xmm10 = sum B[i][*]*x[*]        */

        /* ---- y[i] = alpha * tmp[i] + beta * (B dot) ------------------- */
        vmulsd  %xmm0, %xmm8, %xmm8      /* alpha * tmp[i]                  */
        vmulsd  %xmm1, %xmm10, %xmm10    /* beta  * bdot                    */
        vaddsd  %xmm10, %xmm8, %xmm8
        vmovsd  %xmm8, (%r9)

        /* ---- next row ----------------------------------------------- */
        add     $8, %rcx                 /* tmp++                           */
        add     $8, %r9                  /* y++                             */
        add     %r10, %rsi               /* A += n*8                        */
        add     %r10, %rdx               /* B += n*8                        */
        dec     %rax
        jnz     .Lrow

        vzeroupper
        pop     %rbx
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
