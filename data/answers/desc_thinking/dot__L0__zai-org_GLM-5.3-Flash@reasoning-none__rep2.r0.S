/* call-id: 425281 */

        .text
        .p2align 4
        .globl  dot
        .type   dot, @function
/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64:
 *   %rdi = n, %rsi = x, %rdx = y, result returned in %xmm0.
 *
 * Main loop: 8 doubles per iteration using AVX (256-bit), with
 * two independent vector accumulators to hide add latency.
 * Cleanup: scalar loop over the last n % 8 elements, then the
 * vector partial sums are folded into the scalar accumulator.
 * No calls, no stack use, all registers caller-saved.
 */
dot:
        .cfi_startproc

        vxorpd  %xmm0, %xmm0, %xmm0     /* scalar accumulator = +0.0 */
        vxorpd  %ymm3, %ymm3, %ymm3     /* vector accumulator A = 0 */
        vxorpd  %ymm4, %ymm4, %ymm4     /* vector accumulator B = 0 */

        movq    %rdi, %rax
        andq    $7, %rax                /* %rax = tail count (n % 8), 0..7 */
        movq    %rdi, %rcx
        shrq    $3, %rcx                /* %rcx = number of 8-element blocks */
        jz      .Lhoriz                 /* no full blocks */

        .p2align 5
.Lblockloop:
        vmovupd  (%rsi), %ymm1
        vmovupd  (%rdx), %ymm2
        vmulpd   %ymm2, %ymm1, %ymm1    /* x[i..i+3] * y[i..i+3] */
        vaddpd   %ymm1, %ymm3, %ymm3
        vmovupd  32(%rsi), %ymm1
        vmovupd  32(%rdx), %ymm2
        vmulpd   %ymm2, %ymm1, %ymm1    /* x[i+4..i+7] * y[i+4..i+7] */
        vaddpd   %ymm1, %ymm4, %ymm4
        addq     $64, %rsi
        addq     $64, %rdx
        subq     $1, %rcx
        jne      .Lblockloop

.Lhoriz:
        vaddpd        %ymm4, %ymm3, %ymm3    /* merge chains: [r0 r1 r2 r3] */
        vextractf128  $0x1, %ymm3, %xmm1     /* %xmm1 = [r2 r3] */
        vaddpd        %xmm1, %xmm3, %xmm3    /* [r0+r2, r1+r3] */
        vunpckhpd     %xmm3, %xmm3, %xmm1    /* both lanes = r1+r3 */
        vzeroupper
        vaddsd        %xmm1, %xmm3, %xmm0    /* vector total folded into acc */

.Ltail:
        testq   %rax, %rax
        je      .Ldone
        .p2align 4
.Ltailloop:
        vmovsd  (%rsi), %xmm1
        vmulsd  (%rdx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rsi
        addq    $8, %rdx
        subq    $1, %rax
        jne     .Ltailloop
.Ldone:
        ret

        .cfi_endproc
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
