/*
 * gesummv -- PolyBench-style kernel:  y = alpha*A*x + beta*B*x
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 *
 * Arguments (System V AMD64):
 *   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
 *   rcx = tmp (not needed -> reused as scratch), r8 = x, r9 = y.
 *
 * Strategy: for every row i compute simultaneously
 *     sA = sum_j A[i*n+j]*x[j]    and    sB = sum_j B[i*n+j]*x[j]
 * with AVX (256-bit) arithmetic: two 4-lane accumulators per matrix,
 * 8 doubles per iteration, then one 4-wide block for n%4 leftovers
 * and a scalar tail for the last n%8 elements.
 * Finally  y[i] = alpha*sA + beta*sB.
 * tmp is scribbled-on never (its contents are not checked).
 * Only AVX/XMM instructions (no AVX-512, no FMA, no calls).
 */

/* call-id: 693196 */

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        /* rax = number of rows left to process */
        mov     %rdi, %rax
        test    %rax, %rax
        je      .Ldone
        /* r11 = row stride in bytes = 8*n */
        mov     %rdi, %r11
        shl     $3, %r11

.Lrow:  /* rsi -> &A[i][0], rdx -> &B[i][0], r9 -> &y[i] */
        vxorpd  %ymm2, %ymm2, %ymm2     /* accA, lanes j = 8k + 0..3      */
        vxorpd  %ymm3, %ymm3, %ymm3     /* accA, lanes j = 8k + 4..7      */
        vxorpd  %ymm4, %ymm4, %ymm4     /* accB, lanes j = 8k + 0..3      */
        vxorpd  %ymm5, %ymm5, %ymm5     /* accB, lanes j = 8k + 4..7      */
        vxorpd  %xmm8, %xmm8, %xmm8     /* scalar tail sum for A row      */
        vxorpd  %xmm9, %xmm9, %xmm9     /* scalar tail sum for B row      */
        xor     %r10, %r10              /* j = 0                          */
        lea     -7(%rdi), %rcx          /* vector loop runs while j<n-7  */
        cmp     %rcx, %r10
        jge     .Ltail4
.Lvec8:
        vmovupd (%r8,%r10,8), %ymm6     /* x[j .. j+3]                    */
        vmulpd  (%rsi,%r10,8), %ymm6, %ymm7   /* A row * x                */
        vaddpd  %ymm7, %ymm2, %ymm2
        vmulpd  (%rdx,%r10,8), %ymm6, %ymm7   /* B row * x                */
        vaddpd  %ymm7, %ymm4, %ymm4
        vmovupd 32(%r8,%r10,8), %ymm6   /* x[j+4 .. j+7]                  */
        vmulpd  32(%rsi,%r10,8), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3
        vmulpd  32(%rdx,%r10,8), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm5, %ymm5
        add     $8, %r10                /* j += 8                         */
        cmp     %rcx, %r10
        jl      .Lvec8

.Ltail4:                                /* one more 4-wide block?         */
        lea     -4(%rdi), %rcx
        cmp     %rcx, %r10
        jg      .Lscalar
        vmovupd (%r8,%r10,8), %ymm6
        vmulpd  (%rsi,%r10,8), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2
        vmulpd  (%rdx,%r10,8), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm4, %ymm4
        add     $4, %r10

.Lscalar:                               /* 0..3 elements left             */
        cmp     %r10, %rdi
        jle     .Lreduce
.Lscloop:
        vmovsd  (%r8,%r10,8), %xmm7     /* x[j]                           */
        vmulsd  (%rsi,%r10,8), %xmm7, %xmm6
        vaddsd  %xmm6, %xmm8, %xmm8
        vmulsd  (%rdx,%r10,8), %xmm7, %xmm6
        vaddsd  %xmm6, %xmm9, %xmm9
        inc     %r10
        cmp     %r10, %rdi
        jg      .Lscloop

.Lreduce:                               /* horizontal totals              */
        vaddpd  %ymm3, %ymm2, %ymm2     /* merge the two accA halves      */
        vaddpd  %ymm5, %ymm4, %ymm4     /* merge the two accB halves      */
        vextractf128 $1, %ymm2, %xmm6
        vaddpd  %xmm6, %xmm2, %xmm2     /* lane0 = s0+s2, lane1 = s1+s3   */
        vhaddpd %xmm2, %xmm2, %xmm6     /* lane0 = sA (vector part)       */
        vaddsd  %xmm8, %xmm6, %xmm6     /* + scalar tail                  */
        vextractf128 $1, %ymm4, %xmm7
        vaddpd  %xmm7, %xmm4, %xmm4
        vhaddpd %xmm4, %xmm4, %xmm7     /* lane0 = sB (vector part)       */
        vaddsd  %xmm9, %xmm7, %xmm7     /* + scalar tail                  */
        /* y[i] = alpha*sA + beta*sB */
        vmulsd  %xmm6, %xmm0, %xmm6
        vmulsd  %xmm7, %xmm1, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmovsd  %xmm6, (%r9)

        add     %r11, %rsi              /* next A row                     */
        add     %r11, %rdx              /* next B row                     */
        add     $8, %r9                 /* next y element                 */
        dec     %rax
        jnz     .Lrow

.Ldone:
        vzeroupper
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
