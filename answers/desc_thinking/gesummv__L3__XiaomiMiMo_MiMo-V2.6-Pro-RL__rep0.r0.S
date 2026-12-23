/*  gesummv.S
 *
 *  void gesummv(long n, double alpha, double beta, const double *A,
 *               const double *B, double *tmp, const double *x, double *y);
 *
 *  y[i] = alpha * sum_j A[i][j] * x[j]  +  beta * sum_j B[i][j] * x[j]
 *
 *  A and B are n x n row-major, tmp/x/y have n elements.
 *  tmp is used only as caller-provided scratch and never read/written here;
 *  all local state lives in registers (no stack frame, no calls).
 *
 *  System V AMD64 ABI:
 *      %rdi = n, %xmm0 = alpha, %xmm1 = beta,
 *      %rsi = A, %rdx = B, %rcx = tmp (unused), %r8 = x, %r9 = y
 *
 *  Register allocation:
 *      %rdi        n (kept for the whole call)
 *      %r10        row counter
 *      %r11        row stride in bytes (8*n)
 *      %r8 / %rcx  x base pointer / running x pointer
 *      %rsi / %rdx running A and B row pointers
 *      %r9         running y pointer
 *      %rax        inner loop counter / tail count
 *      %ymm4-7     4-wide partial sums (A0, A1, B0, B1)
 *      %xmm12/13   tail partial sums (A, B)
 *      %xmm15/14   alpha / beta
 */

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        test    %rdi, %rdi              /* n >= 1 is guaranteed, but be safe   */
        jle     .Lexit

        lea     (,%rdi,8), %r11         /* row stride in bytes = 8*n           */
        mov     %rdi, %r10              /* row counter                         */
        /* %xmm15 = alpha, %xmm14 = beta (kept untouched until the reduction) */

.Lrow:
        vxorpd  %ymm4, %ymm4, %ymm4     /* acc A (low 4 columns)               */
        vxorpd  %ymm5, %ymm5, %ymm5     /* acc A (high 4 columns)              */
        vxorpd  %ymm6, %ymm6, %ymm6     /* acc B (low 4 columns)               */
        vxorpd  %ymm7, %ymm7, %ymm7     /* acc B (high 4 columns)              */
        vxorpd  %xmm12, %xmm12, %xmm12  /* scalar tail acc A                   */
        vxorpd  %xmm13, %xmm13, %xmm13  /* scalar tail acc B                   */

        mov     %r8, %rcx               /* restart x at the beginning of row   */
        mov     %rdi, %rax
        shr     $3, %rax                /* n / 8 chunks of 8 doubles           */
        test    %rax, %rax
        je      .Lrem4

        .p2align 4
.Lvec8:                                 /* process 8 columns per iteration     */
        vmovupd (%rcx), %ymm0           /* x[j .. j+3]                         */
        vmovupd 32(%rcx), %ymm1         /* x[j+4 .. j+7]                       */
        vmovupd (%rsi), %ymm2           /* A[i][j .. j+3]                      */
        vmovupd 32(%rsi), %ymm3         /* A[i][j+4 .. j+7]                    */
        vmovupd (%rdx), %ymm8           /* B[i][j .. j+3]                      */
        vmovupd 32(%rdx), %ymm9         /* B[i][j+4 .. j+7]                    */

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

.Lrem4:                                 /* one 4-wide chunk if n & 4 is set    */
        mov     %rdi, %rax
        and     $4, %rax
        je      .Lcinit

        vmovupd (%rcx), %ymm0           /* x[j .. j+3]                         */
        vmovupd (%rsi), %ymm2           /* A[i][j .. j+3]                      */
        vmovupd (%rdx), %ymm8           /* B[i][j .. j+3]                      */
        vmulpd  %ymm0, %ymm2, %ymm10
        vaddpd  %ymm10, %ymm4, %ymm4
        vmulpd  %ymm0, %ymm8, %ymm11
        vaddpd  %ymm11, %ymm6, %ymm6

        add     $32, %rcx
        add     $32, %rsi
        add     $32, %rdx

.Lcinit:                                /* at most 3 remaining columns         */
        mov     %rdi, %rax
        and     $3, %rax
        je      .Lreduce

.Lscalar:
        vmovsd  (%rcx), %xmm0           /* x[j]                                */
        vmovsd  (%rsi), %xmm2           /* A[i][j]                             */
        vmovsd  (%rdx), %xmm8           /* B[i][j]                             */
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
        vaddpd  %ymm5, %ymm4, %ymm4     /* fold the two A accumulators         */
        vaddpd  %ymm7, %ymm6, %ymm6     /* fold the two B accumulators         */
        vextractf128 $1, %ymm4, %xmm5
        vextractf128 $1, %ymm6, %xmm7
        vaddpd  %xmm5, %xmm4, %xmm4     /* 2 partial sums for A                */
        vaddpd  %xmm7, %xmm6, %xmm6     /* 2 partial sums for B                */
        vaddpd  %xmm12, %xmm4, %xmm4    /* add scalar tail A                   */
        vaddpd  %xmm13, %xmm6, %xmm6    /* add scalar tail B                   */
        vhaddpd %xmm4, %xmm4, %xmm4     /* full dot product of A row  (lane 0) */
        vhaddpd %xmm6, %xmm6, %xmm6     /* full dot product of B row  (lane 0) */
        vmulsd  %xmm15, %xmm4, %xmm4    /* alpha * (A x)_i                     */
        vmulsd  %xmm14, %xmm6, %xmm6    /* beta  * (B x)_i                     */
        vaddsd  %xmm6, %xmm4, %xmm0
        vmovsd  %xmm0, (%r9)            /* y[i]                                */

        add     %r11, %rsi              /* next row of A                       */
        add     %r11, %rdx              /* next row of B                       */
        add     $8, %r9                 /* next y element                      */
        dec     %r10
        jnz     .Lrow

        vzeroupper
.Lexit:
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
