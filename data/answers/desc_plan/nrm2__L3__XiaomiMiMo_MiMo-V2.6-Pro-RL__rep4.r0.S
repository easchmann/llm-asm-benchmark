/*
 * double nrm2(long n, const double *x)
 *
 * x86-64, System V AMD64 ABI, GNU assembler (AT&T syntax).
 * Returns sqrt( x[0]^2 + x[1]^2 + ... + x[n-1]^2 ) in %xmm0.
 *
 * Nothing but this function is called; no memory is written; no stack
 * slot and no callee-saved register is used.  AVX (VEX) is used for the
 * vector work, scalar VEX-penciled double ops for the <= 3 tail elements.
 */

        .text
        .p2align 4
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        /* decompose n = 16a + 4b + c
         *   %rdx = a = n >> 4
         *   %rcx = b = (n >> 2) & 3
         *   %rdi = c = n & 3          (n itself is no longer needed)
         * %rsi is used as the running load pointer (caller-saved).
         */
        movq    %rdi, %rdx
        shrq    $4, %rdx
        movq    %rdi, %rcx
        shrq    $2, %rcx
        andq    $3, %rcx
        andq    $3, %rdi

        /* accumulators: ymm0..ymm3 = 4 lane-wise sums, xmm8 = tail sum */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm8, %xmm8, %xmm8

        testq   %rdx, %rdx
        je      .L_B_entry

        .p2align 4
.L_A_loop:                              /* 16 doubles, 128 bytes per iteration */
        vmovupd 0(%rsi),   %ymm4
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%rsi),  %ymm4
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        vmovupd 64(%rsi),  %ymm4
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        vmovupd 96(%rsi),  %ymm4
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3

        addq    $128, %rsi
        subq    $1, %rdx
        jne     .L_A_loop

.L_B_entry:
        testq   %rcx, %rcx
        je      .L_C_entry

        .p2align 4
.L_B_loop:                              /* 4 doubles, 32 bytes per iteration */
        vmovupd (%rsi), %ymm4
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        addq    $32, %rsi
        subq    $1, %rcx
        jne     .L_B_loop

.L_C_entry:
        testq   %rdi, %rdi
        je      .L_reduce

        .p2align 4
.L_C_loop:                              /* 1 double, 8 bytes per iteration */
        vmovsd  (%rsi), %xmm4
        vmulsd  %xmm4, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm8, %xmm8

        addq    $8, %rsi
        subq    $1, %rdi
        jne     .L_C_loop

.L_reduce:
        /* combine the four lane accumulators */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        /* high 128 bits down, then lane-wise add -> 2 doubles */
        vextractf128 $1, %ymm0, %xmm5
        vaddpd  %xmm5, %xmm0, %xmm0

        /* the last two partial sums */
        vpermilpd $1, %xmm0, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0

        /* add the scalar tail, then sqrt */
        vaddsd  %xmm8, %xmm0, %xmm0
        vsqrtsd %xmm0, %xmm0, %xmm0

        vzeroupper
        ret

        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
