/* call-id: 741264 */
/* double nrm2(long n, const double *x)  -- sqrt of sum of squares */

        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:
        /* rdi = n, rsi = x */
        vxorpd  %xmm1, %xmm1, %xmm1        /* acc0 (ymm1) */
        vxorpd  %xmm2, %xmm2, %xmm2        /* acc1 (ymm2) */
        vxorpd  %xmm3, %xmm3, %xmm3        /* acc2 (ymm3) */
        vxorpd  %xmm4, %xmm4, %xmm4        /* acc3 (ymm4) */
        xorl    %eax, %eax                 /* i = 0 */

        testq   %rdi, %rdi
        jle     .Lempty

        /* ---- main loop: 16 doubles per iteration ---- */
        movq    %rdi, %rdx
        andq    $-16, %rdx
        jz      .Ltail4

        .p2align 4
.L16:
        vmovupd   (%rsi,%rax,8), %ymm5
        vmovupd 32(%rsi,%rax,8), %ymm6
        vmovupd 64(%rsi,%rax,8), %ymm7
        vmovupd 96(%rsi,%rax,8), %ymm8
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  %ymm7, %ymm7, %ymm7
        vmulpd  %ymm8, %ymm8, %ymm8
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        vaddpd  %ymm8, %ymm4, %ymm4
        addq    $16, %rax
        cmpq    %rdx, %rax
        jb      .L16

        /* ---- 4 doubles per iteration ---- */
.Ltail4:
        movq    %rdi, %rdx
        andq    $-4, %rdx
        cmpq    %rdx, %rax
        jae     .Lreduce

        .p2align 4
.L4:
        vmovupd (%rsi,%rax,8), %ymm5
        vmulpd  %ymm5, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    $4, %rax
        cmpq    %rdx, %rax
        jb      .L4

        /* ---- horizontal reduction of the 4 accumulators ---- */
.Lreduce:
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        vextractf128 $1, %ymm1, %xmm0
        vaddpd  %xmm0, %xmm1, %xmm0           /* [a0+a2, a1+a3] */
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0           /* scalar sum */

        /* ---- scalar remainder ---- */
        cmpq    %rdi, %rax
        jae     .Ldone

        .p2align 4
.Lsc:
        vmovsd  (%rsi,%rax,8), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lsc

.Ldone:
        vsqrtsd %xmm0, %xmm0, %xmm0
        vzeroupper
        ret

.Lempty:
        vxorpd  %xmm0, %xmm0, %xmm0
        vzeroupper
        ret

        .size   nrm2, .-nrm2
        .section .note.GNU-stack,"",@progbits
