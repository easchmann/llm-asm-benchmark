/*
 * call-id: 645210
 *
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 *   for (long i = 0; i < n; i++) {
 *       y[i] = 0.0;
 *       for (long j = 0; j <= i; j++)
 *           y[i] += L[i * n + j] * x[j];
 *   }
 *
 * L is n x n, row-major, element (i,j) at index i*n+j; only j <= i is
 * used (entries above the diagonal are ignored).  y is write-only.
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI.
 * Uses AVX/AVX2 256-bit instructions only (no AVX-512, no calls).
 */

    .text
    .p2align 4
    .globl trmv
    .type  trmv, @function

trmv:
    /* %rdi = n, %rsi = L, %rdx = x, %rcx = y (System V) */
    test   %rdi, %rdi
    jle    .Ldone                 /* defensive: n <= 0 -> nothing to do    */

    mov    %rsi, %r8              /* %r8 = base of current L row           */
    mov    %rdi, %rsi
    shl    $3, %rsi               /* %rsi = 8*n = row stride in bytes      */
    mov    $1, %rax               /* %rax = m = i+1 = live row length      */

    .p2align 4
.Lrow:
    mov    %r8,  %r10             /* %r10 -> walks current row of L        */
    mov    %rdx, %r11             /* %r11 -> walks x (starts at x[0])      */
    vxorpd %ymm0, %ymm0, %ymm0    /* accumulator A                         */
    vxorpd %ymm1, %ymm1, %ymm1    /* accumulator B (breaks dependency)     */

    mov    %rax, %r9
    shr    $4, %r9                /* number of 16-element groups (pairs)   */
    jz     .Lrem8

    .p2align 4
.Lvec16:
    vmovupd    (%r10), %ymm2
    vmovupd    (%r11), %ymm3
    vmulpd     %ymm3, %ymm2, %ymm2
    vaddpd     %ymm2, %ymm0, %ymm0

    vmovupd 32(%r10), %ymm2
    vmovupd 32(%r11), %ymm3
    vmulpd     %ymm3, %ymm2, %ymm2
    vaddpd     %ymm2, %ymm1, %ymm1

    add    $64, %r10              /* two 8-double chunks = 64 bytes        */
    add    $64, %r11
    dec    %r9                    /* one pair per iteration                */
    jnz    .Lvec16

.Lrem8:
    /* one trailing 8-element chunk iff floor(m/8) is odd (bit 3 of m) */
    test   $8, %rax
    jz     .Ltail

    vmovupd    (%r10), %ymm2
    vmovupd    (%r11), %ymm3
    vmulpd     %ymm3, %ymm2, %ymm2
    vaddpd     %ymm2, %ymm0, %ymm0
    add    $32, %r10
    add    $32, %r11

.Ltail:
    mov    %rax, %r9
    and    $7, %r9                /* leftover element count = m % 8        */
    jz     .Lhsum

    .p2align 4
.Lscl:
    vmovsd  (%r10), %xmm2
    vmulsd  (%r11), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0   /* VEX.128: upper lanes of ymm0 kept     */
    add    $8, %r10
    add    $8, %r11
    dec    %r9
    jnz    .Lscl

.Lhsum:
    /* combine both accumulators, then horizontal sum -> total */
    vaddpd       %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0    /* {c0+c2, c1+c3}                  */
    vhaddpd      %xmm0, %xmm0, %xmm0    /* low double = grand total        */
    vmovsd       %xmm0, (%rcx)          /* y[i] = total                    */

    add    %rsi, %r8              /* advance to next row of L              */
    add    $8,  %rcx              /* advance y                             */
    inc    %rax                   /* next row has one more live column     */
    dec    %rdi
    jnz    .Lrow

.Ldone:
    vzeroupper
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
