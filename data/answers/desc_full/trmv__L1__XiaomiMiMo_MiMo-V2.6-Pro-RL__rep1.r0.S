/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 *   y[i] = sum_{j=0..i} L[i*n + j] * x[j]
 *
 * L is row-major n x n; only j <= i of every row is used.
 *
 * System V AMD64 ABI:  n -> %rdi,  L -> %rsi,  x -> %rdx,  y -> %rcx
 *
 * Register allocation (everything is caller-saved, no stack frame needed):
 *   %rdi  : number of rows still to process
 *   %rsi  : base address of the current row of L
 *   %rdx  : base address of x              (kept for the whole call)
 *   %rcx  : address of the current element of y
 *   %r8   : 8*n   (row stride of L, in bytes)
 *   %r9   : live length of the current row  (i + 1)
 *   %r10  : read pointer into the current row of L
 *   %r11  : read pointer into x
 *   %rax  : elements of the current row that are still to be summed
 *   %ymm0..%ymm3 : four 4-wide vector accumulators
 *   %xmm9 : scalar accumulator for the 0..3 left-over element(s)
 *
 * Only SSE2/AVX/AVX2 floating point instructions are used (no FMA, no AVX-512).
 */

        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        cmp     $1, %rdi
        jb      .Ldone                  /* n >= 1 is guaranteed, but be safe */

        mov     %rdi, %r8
        shl     $3, %r8                 /* %r8 = 8*n = bytes per row of L   */
        mov     $1, %r9                 /* current row holds i+1 elements   */

        .p2align 4
.Lrow:
        vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator 0                    */
        vxorpd  %ymm1, %ymm1, %ymm1     /* accumulator 1                    */
        vxorpd  %ymm2, %ymm2, %ymm2     /* accumulator 2                    */
        vxorpd  %ymm3, %ymm3, %ymm3     /* accumulator 3                    */
        vxorpd  %ymm9, %ymm9, %ymm9     /* scalar tail accumulator (lane 0) */

        mov     %rsi, %r10              /* scan pointer over L[i][0..i]     */
        mov     %rdx, %r11              /* scan pointer over x[0..i]        */
        mov     %r9, %rax               /* elements left in this row        */

        cmp     $16, %rax
        jb      .Lchk4

        .p2align 4
.Lbig:                                  /* 16 elements per iteration        */
        vmovupd  0(%r10), %ymm4
        vmulpd   0(%r11), %ymm4, %ymm4
        vaddpd   %ymm4, %ymm0, %ymm0

        vmovupd 32(%r10), %ymm5
        vmulpd  32(%r11), %ymm5, %ymm5
        vaddpd   %ymm5, %ymm1, %ymm1

        vmovupd 64(%r10), %ymm6
        vmulpd  64(%r11), %ymm6, %ymm6
        vaddpd   %ymm6, %ymm2, %ymm2

        vmovupd 96(%r10), %ymm7
        vmulpd  96(%r11), %ymm7, %ymm7
        vaddpd   %ymm7, %ymm3, %ymm3

        add     $128, %r10
        add     $128, %r11
        sub     $16, %rax
        cmp     $16, %rax
        jae     .Lbig

.Lchk4:
        cmp     $4, %rax
        jb      .Ltail

        .p2align 4
.Lvec4:                                 /* 4 elements per iteration         */
        vmovupd  0(%r10), %ymm4
        vmulpd   0(%r11), %ymm4, %ymm4
        vaddpd   %ymm4, %ymm0, %ymm0

        add     $32, %r10
        add     $32, %r11
        sub     $4, %rax
        cmp     $4, %rax
        jae     .Lvec4

.Ltail:                                 /* 0..3 scalar elements             */
        test    %rax, %rax
        jz      .Lfold
.Ltailloop:
        vmovsd  0(%r10), %xmm4
        vmulsd  0(%r11), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm9, %xmm9     /* note: %xmm9 never holds data     */
        add     $8, %r10
        add     $8, %r11
        dec     %rax
        jne     .Ltailloop

.Lfold:                                 /* horizontal sum of accumulators   */
        vextractf128 $1, %ymm0, %xmm4
        vextractf128 $1, %ymm1, %xmm5
        vextractf128 $1, %ymm2, %xmm6
        vextractf128 $1, %ymm3, %xmm7

        vaddpd  %xmm4, %xmm0, %xmm0     /* pair up the lanes of each acc    */
        vaddpd  %xmm5, %xmm1, %xmm1
        vaddpd  %xmm6, %xmm2, %xmm2
        vaddpd  %xmm7, %xmm3, %xmm3

        vaddpd  %xmm1, %xmm0, %xmm0     /* combine the four accumulators    */
        vaddpd  %xmm3, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0     /* xmm0 = [s0, s1]                  */

        vunpckhpd %xmm0, %xmm0, %xmm4   /* xmm4 = [s1, s1]                  */
        vaddpd  %xmm4, %xmm0, %xmm0     /* lane 0 = s0 + s1                 */
        vaddsd  %xmm9, %xmm0, %xmm0     /* plus the scalar leftovers        */
        vmovsd  %xmm0, (%rcx)           /* y[i] = ...                       */

        add     %r8, %rsi               /* next row of L                    */
        add     $8, %rcx                /* next element of y                */
        inc     %r9                     /* next row is one element longer   */
        dec     %rdi
        jne     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
