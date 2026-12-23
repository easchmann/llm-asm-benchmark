/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 *   for i in 0..n-1:
 *       y[i] = sum_{j=0..i} L[i*n+j] * x[j]
 *
 * L is row-major n x n, only the lower triangle (j <= i) is used.
 * GNU assembler, AT&T syntax, System V AMD64 ABI.
 *
 * call-id: 381110
 */

    .text
    .p2align 4
    .globl trmv
    .type  trmv, @function

trmv:
    /* %rdi = n, %rsi = L, %rdx = x, %rcx = y  (System V) */
    test   %rdi, %rdi
    jle    .Ldone                 /* defensive: n <= 0 -> nothing to do */

    mov    %rsi, %r8              /* %r8 = base of current L row          */
    mov    %rdi, %rsi
    shl    $3, %rsi               /* %rsi = 8*n = row stride in bytes     */
    mov    $1, %rax               /* %rax = m = i+1 = active row length   */

    .p2align 4
.Lrow:
    mov    %r8, %r10              /* %r10 -> walks current row of L       */
    mov    %rdx, %r11             /* %r11 -> walks x                      */
    vxorpd %ymm0, %ymm0, %ymm0    /* accumulator A                        */
    vxorpd %ymm4, %ymm4, %ymm4    /* accumulator B (breaks dependency)    */

    mov    %rax, %r9
    and    $-8, %r9               /* # elements handled by SIMD kernel    */
    jz     .Ltail

    .p2align 4
.Lvec8:
    vmovupd (%r10), %ymm1
    vmovupd (%r11), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    vmovupd 32(%r10), %ymm2
    vmovupd 32(%r11), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4

    add    $64, %r10
    add    $64, %r11
    sub    $8, %r9
    jnz    .Lvec8

.Ltail:
    mov    %rax, %r9
    and    $7, %r9                /* leftover count = m % 8               */
    jz     .Lhsum

    .p2align 4
.Lscl:
    vmovsd (%r10), %xmm1
    vmulsd (%r11), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add    $8, %r10
    add    $8, %r11
    dec    %r9
    jnz    .Lscl

.Lhsum:
    /* combine both accumulators, then horizontal sum -> total */
    vaddpd       %ymm4, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0    /* {p0+p2, p1+p3}              */
    vhaddpd      %xmm0, %xmm0, %xmm0    /* low double = grand total    */
    vmovsd       %xmm0, (%rcx)          /* y[i] = total                */

    add    $8, %rcx               /* advance y                            */
    add    %rsi, %r8              /* advance to next row of L             */
    inc    %rax                   /* next row is one element longer       */
    dec    %rdi
    jnz    .Lrow

.Ldone:
    vzeroupper
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
