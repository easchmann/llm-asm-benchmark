/*
 * double dot(long n, const double *x, const double *y);
 *
 * x86-64, System V ABI:  n -> %rdi, x -> %rsi, y -> %rdx, result in %xmm0.
 *
 * Strategy (AVX2, no FMA, no AVX-512):
 *   1) blocks of 32 doubles, four independent 8-wide accumulators
 *      (32 doubles = 256 bytes per iteration)
 *   2) blocks of 8 doubles folded into one 8-wide accumulator
 *   3) horizontal reduction of the 8 lanes
 *   4) scalar tail for the remaining < 8 elements
 *
 * All loads are unaligned-capable (vmovupd), so any alignment is accepted.
 */

        .text
        .globl  dot
        .type   dot, @function
dot:
        mov     %rdi, %rcx                  /* rcx = remaining element count  */

        vpxor   %ymm0, %ymm0, %ymm0         /* four independent accumulators  */
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3

        cmp     $32, %rcx
        jb      .Lrest32

        .align  16
.Lloop32:
        vmovupd   0(%rsi), %ymm4
        vmovupd   0(%rdx), %ymm5
        vmulpd    %ymm5, %ymm4, %ymm6
        vaddpd    %ymm6, %ymm0, %ymm0

        vmovupd  64(%rsi), %ymm4
        vmovupd  64(%rdx), %ymm5
        vmulpd    %ymm5, %ymm4, %ymm6
        vaddpd    %ymm6, %ymm1, %ymm1

        vmovupd 128(%rsi), %ymm4
        vmovupd 128(%rdx), %ymm5
        vmulpd    %ymm5, %ymm4, %ymm6
        vaddpd    %ymm6, %ymm2, %ymm2

        vmovupd 192(%rsi), %ymm4
        vmovupd 192(%rdx), %ymm5
        vmulpd    %ymm5, %ymm4, %ymm6
        vaddpd    %ymm6, %ymm3, %ymm3

        add     $256, %rsi
        add     $256, %rdx
        sub     $32, %rcx
        cmp     $32, %rcx
        jae     .Lloop32

.Lrest32:
        vaddpd  %ymm1, %ymm0, %ymm0         /* fold the 4 partial sums        */
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0

        cmp     $8, %rcx
        jb      .Lreduce

        .align  16
.Lloop8:
        vmovupd   (%rsi), %ymm4
        vmovupd   (%rdx), %ymm5
        vmulpd    %ymm5, %ymm4, %ymm6
        vaddpd    %ymm6, %ymm0, %ymm0

        add     $64, %rsi
        add     $64, %rdx
        sub     $8, %rcx
        cmp     $8, %rcx
        jae     .Lloop8

.Lreduce:
        vextractf128 $1, %ymm0, %xmm1       /* sum the 8 lanes                */
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0         /* xmm0 low = full vector sum     */

        test    %rcx, %rcx
        jz      .Ldone

.Ltail:
        vmovsd  (%rsi), %xmm1               /* scalar remainder (< 8 elems)   */
        vmovsd  (%rdx), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        add     $8, %rsi
        add     $8, %rdx
        dec     %rcx
        jnz     .Ltail

.Ldone:
        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
