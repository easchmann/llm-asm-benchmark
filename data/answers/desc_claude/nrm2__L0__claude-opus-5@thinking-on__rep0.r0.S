/* nrm2: double nrm2(long n, const double *x)
 *   returns sqrt(sum_{i<n} x[i]*x[i])
 *
 * SysV AMD64:  rdi = n, rsi = x, result in xmm0
 * Uses AVX2 + FMA (no AVX-512).
 */

        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:
        /* four vector accumulators + one scalar accumulator */
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3
        vxorpd  %xmm8, %xmm8, %xmm8

        movq    %rdi, %rcx              /* remaining element count */

        cmpq    $16, %rcx
        jb      .Ltail8

        .p2align 4
.Lloop16:
        vmovupd   (%rsi), %ymm4
        vmovupd 32(%rsi), %ymm5
        vmovupd 64(%rsi), %ymm6
        vmovupd 96(%rsi), %ymm7
        vfmadd231pd %ymm4, %ymm4, %ymm0
        vfmadd231pd %ymm5, %ymm5, %ymm1
        vfmadd231pd %ymm6, %ymm6, %ymm2
        vfmadd231pd %ymm7, %ymm7, %ymm3
        addq    $128, %rsi
        subq    $16, %rcx
        cmpq    $16, %rcx
        jae     .Lloop16

.Ltail8:
        cmpq    $8, %rcx
        jb      .Ltail4
        vmovupd   (%rsi), %ymm4
        vmovupd 32(%rsi), %ymm5
        vfmadd231pd %ymm4, %ymm4, %ymm0
        vfmadd231pd %ymm5, %ymm5, %ymm1
        addq    $64, %rsi
        subq    $8, %rcx

.Ltail4:
        cmpq    $4, %rcx
        jb      .Ltail1
        vmovupd   (%rsi), %ymm4
        vfmadd231pd %ymm4, %ymm4, %ymm2
        addq    $32, %rsi
        subq    $4, %rcx

.Ltail1:
        testq   %rcx, %rcx
        jz      .Lreduce

        .p2align 4
.Lscalar:
        vmovsd  (%rsi), %xmm4
        vfmadd231sd %xmm4, %xmm4, %xmm8
        addq    $8, %rsi
        decq    %rcx
        jnz     .Lscalar

.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0     /* [a0+a2, a1+a3] */
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm8, %xmm0, %xmm0

        vsqrtsd %xmm0, %xmm0, %xmm0
        vzeroupper
        ret

        .size   nrm2, .-nrm2
        .section .note.GNU-stack,"",@progbits
