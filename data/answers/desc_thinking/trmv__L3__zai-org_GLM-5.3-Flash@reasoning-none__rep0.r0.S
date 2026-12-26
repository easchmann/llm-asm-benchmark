/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * y[i] = sum_{j=0..i} L[i*n + j] * x[j]   for i = 0 .. n-1
 *
 * L is an n x n row-major matrix; only the lower triangle (j <= i,
 * diagonal included) is read.  x has n elements, y is write-only.
 * n >= 1, no arrays overlap.
 *
 * System V AMD64:  rdi = n   rsi = L   rdx = x   rcx = y
 *
 * Per row i, compute the dot product L[i][0..i] * x[0..i]:
 *   - main loop: 8 doubles per iteration, two 4-lane AVX accumulators
 *   - then one 4-double block
 *   - then a scalar tail, kept in its own register and folded in during
 *     the final horizontal add.  (128-bit VEX instructions zero the
 *     upper half of their destination YMM register, so no 128-bit op
 *     is allowed to touch the vector accumulators before the merge.)
 */

        .text
        .p2align 4
        .globl  trmv
        .type   trmv, @function
trmv:
        /* rdi = n, rsi = row base (L), rdx = x cursor, rcx = y cursor,
           rax = row cursor, r8 = i, r9 = remaining length, r10 = x base */
        mov     %rdx, %r10              /* r10 = base of x                 */
        xor     %r8d, %r8d              /* r8  = i = 0                     */

.Louter:                                /* ---- row i --------------------- */
        mov     %r10, %rdx              /* x cursor back to x[0]           */
        mov     %rsi, %rax              /* row cursor = base of row i      */
        vpxor   %xmm0, %xmm0, %xmm0     /* vector acc 0 = 0                */
        vpxor   %xmm1, %xmm1, %xmm1     /* vector acc 1 = 0                */
        lea     1(%r8), %r9             /* r9 = row length m = i + 1       */

.Lblk8:                                 /* ---- 8 doubles per iteration --- */
        cmp     $8, %r9
        jb      .Lblk4
        vmovupd (%rax), %ymm2
        vmovupd (%rdx), %ymm3
        vmovupd 32(%rax), %ymm4
        vmovupd 32(%rdx), %ymm5
        vmulpd  %ymm3, %ymm2, %ymm2
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm1, %ymm1
        add     $64, %rax
        add     $64, %rdx
        sub     $8, %r9
        jmp     .Lblk8

.Lblk4:                                 /* ---- 4 doubles ----------------- */
        cmp     $4, %r9
        jb      .Ltail
        vmovupd (%rax), %ymm2
        vmovupd (%rdx), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        add     $32, %rax
        add     $32, %rdx
        sub     $4, %r9

.Ltail:                                 /* ---- remaining 1..3 doubles ---- */
        vpxor   %xmm3, %xmm3, %xmm3     /* scalar acc = 0 (even if unused) */
        test    %r9, %r9
        jz      .Lfinish
.Ltail_loop:
        vmovsd  (%rax), %xmm2
        vmulsd  (%rdx), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm3, %xmm3
        add     $8, %rax
        add     $8, %rdx
        dec     %r9
        jnz     .Ltail_loop

.Lfinish:                               /* ---- horizontal sum -> y[i] ---- */
        vaddpd  %ymm1, %ymm0, %ymm0     /* merge the two accumulators      */
        vextractf128 $1, %ymm0, %xmm1   /* xmm1 = upper two lanes          */
        vaddpd  %xmm1, %xmm0, %xmm0     /* xmm0 = {a0+a2, a1+a3}           */
        vaddsd  %xmm3, %xmm0, %xmm0     /* fold in scalar tail sum         */
        vunpckhpd %xmm0, %xmm0, %xmm2   /* xmm2 = {hi, hi}                 */
        vaddsd  %xmm2, %xmm0, %xmm0     /* grand total in low lane         */
        vmovsd  %xmm0, (%rcx)           /* y[i] = result                   */

        lea     (%rsi,%rdi,8), %rsi     /* row base += n -> next row       */
        add     $8, %rcx                /* next output element             */
        inc     %r8
        cmp     %rdi, %r8
        jb      .Louter

        vzeroupper
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
