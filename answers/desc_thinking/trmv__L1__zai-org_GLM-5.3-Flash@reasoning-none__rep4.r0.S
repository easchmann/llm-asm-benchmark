/*****************************************************************************
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * for i in 0..n-1:
 *     y[i] = sum_{j=0}^{i} L[i*n + j] * x[j];
 *
 * L is n x n row-major, only the lower triangle (j <= i) is meaningful;
 * entries above the diagonal are never read.  y is write-only.
 *
 * GNU assembler, AT&T syntax, System V x86-64 ABI.
 * Uses only SSE2/AVX (256-bit AVX1 + scalar VEX ops); no AVX-512, no FMA,
 * no calls, no callee-saved registers touched.  Runtime-size agnostic.
 *
 * Algorithm: per row i, a vectorized (4-doubles-per-lane) dot product of
 * the row prefix L[i][0..i] with x[0..i].  The main loop handles 16
 * elements per iteration into 4 independent accumulators; leftovers are
 * done in 4-wide chunks and finally 1-3 elements scalar.  Horizontal
 * reduction at the end yields y[i], which is stored exactly once.
 ****************************************************************************/

        .text
        .p2align 4
        .globl  trmv
        .type   trmv, @function
trmv:
        /* rdi = n, rsi = L, rdx = x, rcx = y */
        xorl    %r8d, %r8d          /* i = 0                                */

.Lrow:
        movq    %rsi, %r9           /* r9 = &L[i][0] (row base)             */
        movq    %rdx, %r11          /* r11 = x (element pointer)            */
        leaq    1(%r8), %r10        /* r10 = len = i + 1                    */

        vxorpd  %ymm0,  %ymm0,  %ymm0    /* acc0 = 0                        */
        vxorpd  %ymm1,  %ymm1,  %ymm1    /* acc1 = 0                        */
        vxorpd  %ymm12, %ymm12, %ymm12   /* acc2 = 0                        */
        vxorpd  %ymm13, %ymm13, %ymm13   /* acc3 = 0                        */
        vxorpd  %xmm14, %xmm14, %xmm14   /* scalar tail accumulator = 0     */

        movq    %r10, %rax
        shrq    $4, %rax            /* rax = number of full 16-elem chunks  */
        testq   %rax, %rax
        je      .Lrem16

.Lv16:                              /* ---- main loop: 16 elements/pass ---- */
        vmovupd    (%r9),   %ymm2       /* L[j+0 .. j+3]                    */
        vmovupd    32(%r9), %ymm3       /* L[j+4 .. j+7]                    */
        vmovupd    64(%r9), %ymm4       /* L[j+8 .. j+11]                   */
        vmovupd    96(%r9), %ymm5       /* L[j+12.. j+15]                   */
        vmovupd    (%r11),  %ymm6       /* x[j+0 .. j+3]                    */
        vmovupd    32(%r11),%ymm7       /* x[j+4 .. j+7]                    */
        vmovupd    64(%r11),%ymm8       /* x[j+8 .. j+11]                   */
        vmovupd    96(%r11),%ymm9       /* x[j+12.. j+15]                   */
        vmulpd     %ymm6,  %ymm2,  %ymm2
        vmulpd     %ymm7,  %ymm3,  %ymm3
        vmulpd     %ymm8,  %ymm4,  %ymm4
        vmulpd     %ymm9,  %ymm5,  %ymm5
        vaddpd     %ymm2,  %ymm0,  %ymm0
        vaddpd     %ymm3,  %ymm1,  %ymm1
        vaddpd     %ymm4,  %ymm12, %ymm12
        vaddpd     %ymm5,  %ymm13, %ymm13
        addq       $128, %r9
        addq       $128, %r11
        decq       %rax
        jne        .Lv16

.Lrem16:
        andq    $15, %r10           /* r10 = remaining count (0..15)        */

.Lrem4:                             /* ---- leftover 4-wide chunks --------- */
        cmpq    $4, %r10
        jb      .Ltail
        vmovupd (%r9),  %ymm2
        vmovupd (%r11), %ymm3
        vmulpd  %ymm3,  %ymm2,  %ymm2
        vaddpd  %ymm2,  %ymm1,  %ymm1
        addq    $32, %r9
        addq    $32, %r11
        subq    $4,  %r10
        jmp     .Lrem4

.Ltail:                             /* ---- 1..3 scalar elements ----------- */
        testq   %r10, %r10
        je      .Lreduce
.Lsc:
        vmovsd  (%r9),  %xmm2       /* L[i][j]                              */
        vmovsd  (%r11), %xmm3       /* x[j]                                 */
        vmulsd  %xmm3,  %xmm2,  %xmm2
        vaddsd  %xmm2,  %xmm14, %xmm14
        addq    $8, %r9
        addq    $8, %r11
        decq    %r10
        jne     .Lsc

.Lreduce:                           /* ---- horizontal sum of accumulators -- */
        vaddpd        %ymm13, %ymm12, %ymm12
        vaddpd        %ymm1,  %ymm0,  %ymm0
        vaddpd        %ymm12, %ymm0,  %ymm0
        vextractf128  $1,     %ymm0,  %xmm1
        vaddpd        %xmm1,  %xmm0,  %xmm0
        vhaddpd       %xmm0,  %xmm0,  %xmm0     /* both lanes = total         */
        vaddsd        %xmm14, %xmm0,  %xmm0     /* add scalar tail            */
        vmovsd        %xmm0,  (%rcx)            /* y[i] = total               */

        leaq    (%rsi,%rdi,8), %rsi /* row base += n doubles (next row)     */
        addq    $8, %rcx            /* next output element                  */
        incq    %r8                 /* i++                                  */
        cmpq    %rdi, %r8
        jb      .Lrow
        vzeroupper
        ret

        .size   trmv, .-trmv
        .section .note.GNU-stack,"",@progbits
