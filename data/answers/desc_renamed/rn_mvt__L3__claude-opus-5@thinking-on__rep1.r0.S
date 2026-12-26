/* cross_accumulate: u += K*b ; v += K^T*c
 *
 * void cross_accumulate(const double *b, double *v, long n,
 *                       const double *K, double *u, const double *c)
 *   rdi = b, rsi = v, rdx = n, rcx = K, r8 = u, r9 = c
 *
 * K is n x n, column-major: K(i,j) = K[j*n + i]
 *
 * Single pass over K, one column at a time:
 *   for j in 0..n-1:
 *       bj  = b[j]
 *       dot = 0
 *       for i in 0..n-1:
 *           kij  = K[j*n+i]
 *           dot += kij * c[i]
 *           u[i] += bj * kij
 *       v[j] += dot
 *
 * Uses AVX (no FMA, no AVX-512).
 */

    .text
    .globl  cross_accumulate
    .type   cross_accumulate, @function
cross_accumulate:
    test    %rdx, %rdx
    jle     .Lret                     /* n <= 0 : nothing to do */

    push    %rbx

    mov     %rcx, %rax                /* rax = running column pointer      */
    mov     %rdx, %rcx
    and     $-8, %rcx                 /* rcx = n & ~7  (8-wide loop bound)  */
    mov     %rdx, %rbx
    and     $-4, %rbx                 /* rbx = n & ~3  (4-wide loop bound)  */
    xor     %r10, %r10                /* r10 = j = 0                        */

    .p2align 4
.Lcol:
    vbroadcastsd (%rdi,%r10,8), %ymm0 /* ymm0 = b[j] broadcast (xmm0 low=bj)*/
    vxorpd  %ymm1, %ymm1, %ymm1       /* dot accumulator 0                  */
    vxorpd  %ymm2, %ymm2, %ymm2       /* dot accumulator 1                  */
    xor     %r11, %r11                /* i = 0                              */

    test    %rcx, %rcx
    je      .Ltail4

    .p2align 4
.L8:
    vmovupd (%rax,%r11,8),   %ymm3    /* K[i..i+3]   */
    vmovupd 32(%rax,%r11,8), %ymm4    /* K[i+4..i+7] */
    vmovupd (%r9,%r11,8),    %ymm5    /* c[i..i+3]   */
    vmovupd 32(%r9,%r11,8),  %ymm6    /* c[i+4..i+7] */

    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1       /* dot += K*c  */
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    vmulpd  %ymm0, %ymm3, %ymm3       /* bj * K      */
    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd (%r8,%r11,8),   %ymm5     /* u[i..i+3]   */
    vmovupd 32(%r8,%r11,8), %ymm6
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm5, (%r8,%r11,8)
    vmovupd %ymm6, 32(%r8,%r11,8)

    add     $8, %r11
    cmp     %rcx, %r11
    jb      .L8

.Ltail4:
    cmp     %rbx, %r11
    jae     .Lhsum

    vmovupd (%rax,%r11,8), %ymm3
    vmovupd (%r9,%r11,8),  %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd (%r8,%r11,8), %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%r8,%r11,8)
    add     $4, %r11

.Lhsum:
    vaddpd  %ymm2, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1       /* xmm1[0] = partial dot              */

    cmp     %rdx, %r11
    jae     .Lstorev

    .p2align 4
.Lscalar:
    vmovsd  (%rax,%r11,8), %xmm3      /* K[i] */
    vmovsd  (%r9,%r11,8),  %xmm4      /* c[i] */
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1       /* dot += K[i]*c[i] */
    vmulsd  %xmm0, %xmm3, %xmm3       /* bj * K[i] */
    vaddsd  (%r8,%r11,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%r11,8)
    inc     %r11
    cmp     %rdx, %r11
    jb      .Lscalar

.Lstorev:
    vaddsd  (%rsi,%r10,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%r10,8)      /* v[j] += dot */

    lea     (%rax,%rdx,8), %rax       /* next column */
    inc     %r10
    cmp     %rdx, %r10
    jb      .Lcol

    vzeroupper
    pop     %rbx
    ret

.Lret:
    ret
    .size   cross_accumulate, .-cross_accumulate
    .section .note.GNU-stack,"",@progbits
