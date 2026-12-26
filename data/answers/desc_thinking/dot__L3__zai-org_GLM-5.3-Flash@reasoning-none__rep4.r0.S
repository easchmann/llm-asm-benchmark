/*
 * double dot(long n, const double *x, const double *y)
 *
 * GNU as, AT&T syntax, x86-64 System V ABI:
 *   n -> %rdi,   x -> %rsi,   y -> %rdx,   result -> %xmm0
 *
 * Vectorized with AVX (no AVX-512, no function calls, no stack frame):
 *   - main loop: 8 doubles per iteration, two independent accumulators
 *   - second loop: 4 doubles per iteration
 *   - scalar tail handles the last 0..3 elements
 *   - all memory accesses are unaligned-safe (vmovupd / vmovsd /
 *     unaligned memory operands of vmulpd)
 */
        .text
        .p2align 4
        .globl  dot
        .type   dot, @function
dot:
        /* accumulators A (ymm0) and B (ymm3) = +0.0 */
        vpxor   %xmm0, %xmm0, %xmm0
        vpxor   %xmm3, %xmm3, %xmm3

        cmp     $8, %rdi
        jb      .Lrem4

.Lloop8:                                    /* 8 doubles per iteration */
        vmovupd 0(%rsi),   %ymm1
        vmovupd 32(%rsi),  %ymm2
        vmulpd  0(%rdx),   %ymm1, %ymm1
        vmulpd  32(%rdx),  %ymm2, %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm3, %ymm3
        add     $64, %rsi
        add     $64, %rdx
        sub     $8,  %rdi
        cmp     $8,  %rdi
        jae     .Lloop8

.Lrem4:
        cmp     $4, %rdi
        jb      .Lhsum

.Lloop4:                                    /* 4 doubles per iteration */
        vmovupd (%rsi), %ymm1
        vmulpd  (%rdx), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        add     $32, %rsi
        add     $32, %rdx
        sub     $4,  %rdi
        cmp     $4,  %rdi
        jae     .Lloop4

.Lhsum:                                     /* reduce ymm0 -> xmm0 low lane */
        vaddpd        %ymm3, %ymm0, %ymm0    /* merge the two accumulators */
        vextractf128  $1, %ymm0, %xmm1       /* xmm1 = lanes 2,3            */
        vaddpd        %xmm1, %xmm0, %xmm0    /* xmm0 = [p, q]               */
        vzeroupper
        vunpckhpd     %xmm0, %xmm0, %xmm1    /* xmm1 = [q, ...]             */
        vaddpd        %xmm1, %xmm0, %xmm0    /* xmm0[63:0] = p + q          */

        /* scalar tail: remaining n % 4 (0..3) elements */
        test    %rdi, %rdi
        je      .Ldone
.Lsloop:
        vmovsd  (%rsi), %xmm1
        vmulsd  (%rdx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        add     $8, %rsi
        add     $8, %rdx
        sub     $1, %rdi
        jne     .Lsloop

.Ldone:
        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
