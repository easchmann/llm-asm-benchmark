/*
 * double nrm2(long n, const double *x)
 * rdi = n, rsi = x
 *
 * Registers used:
 *   rdi, rsi, rax, rcx         integers
 *   ymm0, ymm1, ymm2, ymm3     accumulators
 *   xmm5                       scalar tail accumulator
 *   ymm4, ymm6, ymm7           scratch
 */
    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    /* n < 1 safety: return +0.0 */
    testq   %rdi, %rdi
    jle     .Lzero

    /* accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0        /* acc0 */
    vxorpd  %ymm1, %ymm1, %ymm1        /* acc1 */
    vxorpd  %ymm2, %ymm2, %ymm2        /* acc2 */
    vxorpd  %ymm3, %ymm3, %ymm3        /* acc3 */
    vxorpd  %xmm5, %xmm5, %xmm5        /* scalar tail accumulator */

    /* number of full 32-double (4x256-bit) blocks */
    movq    %rdi, %rax
    shrq    $5, %rax
    je      .Lrem

.Lblock32:
    vmovupd    (%rsi),    %ymm4        /* scratch regs: ymm4, ymm6, ymm7   */
    vmovupd    32(%rsi),  %ymm6
    vmovupd    64(%rsi),  %ymm7
    vmovupd    96(%rsi),  %ymm4
    vmulpd     %ymm4, %ymm4, %ymm4
    vmulpd     %ymm6, %ymm6, %ymm6
    vmulpd     %ymm7, %ymm7, %ymm7
    vaddpd     %ymm4, %ymm0, %ymm0
    vaddpd     %ymm6, %ymm1, %ymm1
    vaddpd     %ymm7, %ymm2, %ymm2
    vmovupd    (%rsi),    %ymm4
    vmovupd    32(%rsi),  %ymm6
    vmovupd    64(%rsi),  %ymm7
    vmulpd     %ymm4, %ymm4, %ymm4
    vmulpd     %ymm6, %ymm6, %ymm6
    vmulpd     %ymm7, %ymm7, %ymm7
    vaddpd     %ymm4, %ymm0, %ymm0
    vaddpd     %ymm6, %ymm1, %ymm1
    vaddpd     %ymm7, %ymm2, %ymm2
    addq       $256, %rsi
    decq       %rax
    jne        .Lblock32

.Lrem:
    /* remaining elements: n mod 32 */
    movq    %rdi, %rcx
    andq    $31, %rcx

    /* chunks of 4 doubles */
.L4:
    cmpq    $4, %rcx
    jb      .Ltail
    vmovupd    (%rsi), %ymm4
    vmulpd     %ymm4, %ymm4, %ymm4
    vaddpd     %ymm4, %ymm0, %ymm0
    addq       $32, %rsi
    subq       $4, %rcx
    jne        .L4

.Ltail:
    testq   %rcx, %rcx
    je      .Lreduce
.Ltail_loop:
    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm6
    vmovapd %xmm6, %xmm5
    addq    $8, %rsi
    decq    %rcx
    jne     .Ltail_loop

.Lreduce:
    /* horizontal sum of the four accumulators */
    vaddpd     %ymm1, %ymm0, %ymm0
    vaddpd     %ymm3, %ymm2, %ymm2
    vaddpd     %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd     %xmm1, %xmm0, %xmm0

    /* add scalar remainder, take square root */
    vaddsd  %xmm5, %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.Lzero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
