/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 *   Computes y = L * x, where L is an n x n lower triangular matrix
 *   stored row-major (element (i,j) at L[i*n + j]).  Only entries with
 *   j <= i are ever read, so the garbage above the diagonal can never
 *   contaminate the result.  y is written only, one element per row.
 *
 *   For every row i the code evaluates
 *        y[i] = sum_{j=0..i} L[i*n+j] * x[j]
 *   as a dot product of the leading (i+1) entries of row i with x:
 *     - main loop : 16 doubles per iteration (4 AVX ymm chunks) with
 *                   4 independent accumulators to hide FPU latency,
 *     - remainder : one 8-double step, then one 4-double step
 *                   (straight-line, at most once each),
 *     - last 0..3 : scalar vmulsd/vaddsd.
 *   followed by a horizontal reduction and a single vmovsd store.
 *
 *   System V AMD64:  n -> rdi, L -> rsi, x -> rdx, y -> rcx.
 *   Uses only AVX (VEX) instructions; no FMA, no AVX-512, no calls.
 */

        .text
        .p2align 4
        .globl  trmv
        .type   trmv, @function
trmv:
        mov     %rsi, %r10              /* r10 = current row base (= L) */
        mov     %rsi, %r11              /* r11 = L element pointer      */
        mov     %rdx, %r8               /* r8  = x element pointer      */
        xor     %r9d, %r9d              /* r9  = row index i            */
        test    %rdi, %rdi              /* defensive (n >= 1 specified) */
        je      .Ldone

.Lrow:                                  /* ===== dot product for row i = */
        vxorpd  %ymm2, %ymm2, %ymm2     /* vector accumulators = 0       */
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vpxor   %xmm6, %xmm6, %xmm6     /* scalar accumulator = 0        */

        lea     1(%r9), %rax            /* rax = rowBase + (i+1)*8 =     */
        shl     $3, %rax                /*      one past the last valid  */
        add     %r10, %rax              /*      entry of row i           */

        lea     -128(%rax), %rsi        /* limit for 16-double chunks    */
        cmp     %rsi, %r11
        ja      .Ltail8
.Lvec16:
        vmovupd    (%r11), %ymm0
        vmulpd     (%r8),  %ymm0, %ymm0
        vaddpd  %ymm0, %ymm2, %ymm2
        vmovupd 32(%r11), %ymm1
        vmulpd  32(%r8),  %ymm1, %ymm1
        vaddpd  %ymm1, %ymm3, %ymm3
        vmovupd 64(%r11), %ymm0
        vmulpd  64(%r8),  %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        vmovupd 96(%r11), %ymm1
        vmulpd  96(%r8),  %ymm1, %ymm1
        vaddpd  %ymm1, %ymm5, %ymm5
        add     $128, %r11
        add     $128, %r8
        cmp     %rsi, %r11
        jbe     .Lvec16

.Ltail8:                                /* one 8-double step if it fits  */
        lea     -64(%rax), %rsi
        cmp     %rsi, %r11
        ja      .Ltail4
        vmovupd    (%r11), %ymm0
        vmulpd     (%r8),  %ymm0, %ymm0
        vaddpd  %ymm0, %ymm2, %ymm2
        vmovupd 32(%r11), %ymm1
        vmulpd  32(%r8),  %ymm1, %ymm1
        vaddpd  %ymm1, %ymm3, %ymm3
        add     $64, %r11
        add     $64, %r8

.Ltail4:                                /* one 4-double step if it fits  */
        lea     -32(%rax), %rsi
        cmp     %rsi, %r11
        ja      .Lscalar
        vmovupd    (%r11), %ymm0
        vmulpd     (%r8),  %ymm0, %ymm0
        vaddpd  %ymm0, %ymm2, %ymm2
        add     $32, %r11
        add     $32, %r8

.Lscalar:                               /* final 0..3 doubles, scalar    */
        cmp     %rax, %r11
        jae     .Lhsum
.Lsc1:
        vmovsd     (%r11), %xmm0
        vmulsd     (%r8),  %xmm0, %xmm0
        vaddsd  %xmm0, %xmm6, %xmm6
        add     $8, %r11
        add     $8, %r8
        cmp     %rax, %r11
        jb      .Lsc1

.Lhsum:                                 /* horizontal sum, store y[i]    */
        vaddpd  %ymm5, %ymm2, %ymm2
        vaddpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2     /* ymm2 = 4 per-lane sums        */
        vextractf128 $0x1, %ymm2, %xmm0
        vaddpd  %xmm0, %xmm2, %xmm2     /* combine lo/hi pairs           */
        vhaddpd %xmm2, %xmm2, %xmm2     /* low lane = grand total        */
        vaddsd  %xmm6, %xmm2, %xmm2     /* add scalar remainder          */
        vmovsd  %xmm2, (%rcx)           /* y[i] = result                 */

        add     $8, %rcx                /* advance y                     */
        lea     (%r10,%rdi,8), %r10     /* row base += n * 8             */
        mov     %r10, %r11              /* L pointer = next row base     */
        mov     %rdx, %r8               /* x pointer back to x[0]        */
        inc     %r9                     /* ++i                           */
        cmp     %rdi, %r9
        jb      .Lrow                   /* while (i < n)                 */

.Ldone:
        vzeroupper
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
