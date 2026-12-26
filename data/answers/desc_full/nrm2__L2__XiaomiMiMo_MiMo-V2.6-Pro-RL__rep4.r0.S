/* nrm2: return sqrt(sum_{i=0}^{n-1} x[i]^2)  --  x86-64 Linux, SysV ABI, AT&T syntax */

        .text
        .globl  nrm2
        .type   nrm2,@function
        .p2align 5
nrm2:
        /* rdi = n (>= 1), rsi = x  */
        vxorpd  %ymm0, %ymm0, %ymm0      /* vector accumulators              */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm8, %xmm8, %xmm8      /* scalar tail accumulator          */

        movq    %rdi, %rcx                /* remaining element count          */
        cmpq    $16, %rcx
        jb      .Ltail

        /* ---- main loop: 16 doubles (4 ymm loads) per iteration ---- */
        movq    %rcx, %rax
        shrq    $4, %rax                  /* number of 16-element blocks      */
        .p2align 4
.Lloop16:
        vmovupd (%rsi),       %ymm4
        vmovupd 32(%rsi),     %ymm5
        vmovupd 64(%rsi),     %ymm6
        vmovupd 96(%rsi),     %ymm7

        vmulpd  %ymm4, %ymm4, %ymm4
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  %ymm7, %ymm7, %ymm7

        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    $128, %rsi
        decq    %rax
        jne     .Lloop16

        andq    $15, %rcx                 /* leftover elements: 0..15         */

.Ltail:
        /* ---- 4 elements at a time; two 16-byte loads, no out-of-range read ---- */
.Ltail4:
        cmpq    $4, %rcx
        jb      .Ltail1
        vmovupd (%rsi),   %xmm4
        vmovupd 16(%rsi), %xmm5
        vinsertf128 $1, %xmm5, %ymm4, %ymm4
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rsi
        subq    $4, %rcx
        jmp     .Ltail4

        /* ---- final 1..3 elements, scalar ---- */
.Ltail1:
        testq   %rcx, %rcx
        jz      .Lreduce
        vmovsd  (%rsi), %xmm4
        vmulsd  %xmm4, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm8, %xmm8
        addq    $8, %rsi
        decq    %rcx
        jmp     .Ltail1

        /* ---- horizontal reduction and square root ---- */
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0      /* ymm0 lanes: 4 partial sums       */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0      /* xmm0 = (s0+s2, s1+s3)            */
        vhaddpd %xmm0, %xmm0, %xmm0      /* xmm0[0] = total of vector part   */
        vaddsd  %xmm8, %xmm0, %xmm0      /* plus scalar tail part            */
        vsqrtsd %xmm0, %xmm0, %xmm0
        vzeroupper
        ret

        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
