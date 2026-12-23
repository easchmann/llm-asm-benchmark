/*  gesummv.S
 *
 *  void gesummv(long n, double alpha, double beta,
 *               const double *A, const double *B,
 *               double *tmp, const double *x, double *y);
 *
 *  y[i] = alpha * sum_j A[i][j]*x[j]  +  beta * sum_j B[i][j]*x[j]
 *
 *  A, B are n x n row-major; tmp/x/y have n elements.  tmp is used here
 *  only as caller-provided scratch space (never touched), all state lives
 *  in registers.
 *
 *  System V AMD64 ABI:
 *      %rdi  = n
 *      %xmm0 = alpha        %xmm1 = beta
 *      %rsi  = A            %rdx  = B
 *      %rcx  = tmp          %r8   = x
 *      %r9   = y
 *
 *  Register allocation:
 *      %rdi        n (kept for the whole call)
 *      %r10        row counter
 *      %rsi/%rdx   running pointers into the current row of A and B
 *                  (after consuming exactly n elements they already point
 *                  at the next row, so no extra stride is added)
 *      %r8 / %rcx  x base pointer / running x pointer (reset every row)
 *      %r9         running y pointer
 *      %rax        inner loop counter / remainder count
 *      %ymm4/5     8-wide partial sums of the A dot product
 *      %ymm6/7     8-wide partial sums of the B dot product
 *      %xmm12/13   scalar tail sums (A resp. B)
 *      %xmm15/14   alpha / beta
 */

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        test    %rdi, %rdi              /* n >= 1 is guaranteed, be safe      */
        jle     .Ldone

        vmovapd %xmm0, %xmm15           /* xmm15 = alpha (saved: xmm0 is      */
        vmovapd %xmm1, %xmm14           /*         reused below)              */
                                        /* xmm14 = beta                       */

        mov     %rdi, %r10              /* rows remaining                     */

.Lrow:
        vxorpd  %ymm4, %ymm4, %ymm4     /* A accumulators                     */
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6     /* B accumulators                     */
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %xmm12, %xmm12, %xmm12  /* tail accumulators                  */
        vxorpd  %xmm13, %xmm13, %xmm13

        mov     %r8, %rcx               /* restart x at x[0] for this row     */
        mov     %rdi, %rax
        shr     $3, %rax                /* n / 8                              */
        test    %rax, %rax
        je      .Lrem4

        .p2align 4
.Lvec8:                                 /* 8 columns per iteration            */
        vmovupd (%rcx), %ymm0           /* x[j .. j+3]                        */
        vmovupd 32(%rcx), %ymm1         /* x[j+4 .. j+7]                      */
        vmovupd (%rsi), %ymm2           /* A[i][j .. j+3]                     */
        vmovupd 32(%rsi), %ymm3         /* A[i][j+4 .. j+7]                   */
        vmovupd (%rdx), %ymm8           /* B[i][j .. j+3]                     */
        vmovupd 32(%rdx), %ymm9         /* B[i][j+4 .. j+7]                   */

        vmulpd  %ymm0, %ymm2, %ymm10
        vaddpd  %ymm10, %ymm4, %ymm4
        vmulpd  %ymm1, %ymm3, %ymm10
        vaddpd  %ymm10, %ymm5, %ymm5
        vmulpd  %ymm0, %ymm8, %ymm11
        vaddpd  %ymm11, %ymm6, %ymm6
        vmulpd  %ymm1, %ymm9, %ymm11
        vaddpd  %ymm11, %ymm7, %ymm7

        add     $64, %rcx
        add     $64, %rsi
        add     $64, %rdx
        dec     %rax
        jnz     .Lvec8

.Lrem4:                                 /* one 4-wide block if n & 4          */
        mov     %rdi, %rax
        and     $4, %rax
        je      .Lcinit

        vmovupd (%rcx), %ymm0
        vmovupd (%rsi), %ymm2
        vmovupd (%rdx), %ymm8
        vmulpd  %ymm0, %ymm2, %ymm10
        vaddpd  %ymm10, %ymm4, %ymm4
        vmulpd  %ymm0, %ymm8, %ymm11
        vaddpd  %ymm11, %ymm6, %ymm6

        add     $32, %rcx
        add     $32, %rsi
        add     $32, %rdx

.Lcinit:                                /* at most 3 scalar leftovers         */
        mov     %rdi, %rax
        and     $3, %rax
        je      .Lreduce

.Lscalar:
        vmovsd  (%rcx), %xmm0
        vmovsd  (%rsi), %xmm2
        vmovsd  (%rdx), %xmm8
        vmulsd  %xmm0, %xmm2, %xmm10
        vaddsd  %xmm10, %xmm12, %xmm12
        vmulsd  %xmm0, %xmm8, %xmm11
        vaddsd  %xmm11, %xmm13, %xmm13

        add     $8, %rcx
        add     $8, %rsi
        add     $8, %rdx
        dec     %rax
        jnz     .Lscalar

.Lreduce:
        vaddpd  %ymm5, %ymm4, %ymm4     /* fold the two A accumulators        */
        vaddpd  %ymm7, %ymm6, %ymm6     /* fold the two B accumulators        */
        vextractf128 $1, %ymm4, %xmm5
        vextractf128 $1, %ymm6, %xmm7
        vaddpd  %xmm5, %xmm4, %xmm4     /* A: 2 partial sums                  */
        vaddpd  %xmm7, %xmm6, %xmm6     /* B: 2 partial sums                  */
        vaddpd  %xmm12, %xmm4, %xmm4    /* add tail (lane 1 of tails is 0)    */
        vaddpd  %xmm13, %xmm6, %xmm6
        vhaddpd %xmm4, %xmm4, %xmm4     /* full A dot product in lane 0       */
        vhaddpd %xmm6, %xmm6, %xmm6     /* full B dot product in lane 0       */
        vmulsd  %xmm15, %xmm4, %xmm4    /* alpha * (A x)_i                    */
        vmulsd  %xmm14, %xmm6, %xmm6    /* beta  * (B x)_i                    */
        vaddsd  %xmm6, %xmm4, %xmm0
        vmovsd  %xmm0, (%r9)            /* y[i]                               */

        add     $8, %r9                 /* y pointer                          */
        dec     %r10
        jnz     .Lrow                   /* rsi/rdx already at the next row    */

        vzeroupper
.Ldone:
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
