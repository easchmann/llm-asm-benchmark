        .text
        .globl  dot
        .type   dot, @function
dot:
        # System V AMD64:  rdi = n, rsi = x, rdx = y ; result returned in xmm0
        # n >= 1 is guaranteed.

        # Four 4-lane accumulators. xmm8 is the scalar tail accumulator and is
        # deliberately NOT used as a temporary inside the loops.
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm8, %xmm8, %xmm8

        movq    %rdi, %rcx
        shrq    $4, %rcx                # number of 16-element blocks
        je      .Lrest

        .p2align 4
.Lloop16:
        vmovupd         (%rsi),   %ymm4
        vmovupd         (%rdx),   %ymm5
        vmulpd          %ymm5, %ymm4, %ymm4
        vaddpd          %ymm4, %ymm0, %ymm0

        vmovupd       32(%rsi),   %ymm4
        vmovupd       32(%rdx),   %ymm5
        vmulpd          %ymm5, %ymm4, %ymm4
        vaddpd          %ymm4, %ymm1, %ymm1

        vmovupd       64(%rsi),   %ymm4
        vmovupd       64(%rdx),   %ymm5
        vmulpd          %ymm5, %ymm4, %ymm4
        vaddpd          %ymm4, %ymm2, %ymm2

        vmovupd       96(%rsi),   %ymm4
        vmovupd       96(%rdx),   %ymm5
        vmulpd          %ymm5, %ymm4, %ymm4
        vaddpd          %ymm4, %ymm3, %ymm3

        addq            $128, %rsi
        addq            $128, %rdx
        decq            %rcx
        jne             .Lloop16

.Lrest:
        movq    %rdi, %rcx
        andq    $15, %rcx               # remaining elements (0..15)

        # full groups of 4 doubles (at most three of them)
.Lvec4:
        cmpq    $4, %rcx
        jb      .Ltail
        vmovupd  (%rsi), %ymm4
        vmovupd  (%rdx), %ymm5
        vmulpd   %ymm5, %ymm4, %ymm4
        vaddpd   %ymm4, %ymm0, %ymm0
        addq     $32, %rsi
        addq     $32, %rdx
        subq     $4, %rcx
        jmp      .Lvec4

        # 0..3 elements left
.Ltail:
        testq   %rcx, %rcx
        jz      .Lreduce
.Ltail_loop:
        vmovsd   (%rsi), %xmm7
        vmulsd   (%rdx), %xmm7, %xmm7
        vaddsd   %xmm7, %xmm8, %xmm8
        addq     $8, %rsi
        addq     $8, %rdx
        decq     %rcx
        jne      .Ltail_loop

.Lreduce:
        # combine the four 4-lane accumulators to a single scalar in xmm0
        vaddpd          %ymm1, %ymm0, %ymm0
        vaddpd          %ymm3, %ymm2, %ymm2
        vaddpd          %ymm2, %ymm0, %ymm0
        vextractf128    $1, %ymm0, %xmm1
        vaddpd          %xmm1, %xmm0, %xmm0     # low half: two partial sums
        vpermilpd       $1, %xmm0, %xmm1
        vaddsd          %xmm1, %xmm0, %xmm0     # lane 0 = all vector partials
        vaddsd          %xmm8, %xmm0, %xmm0     # add scalar tail accumulator
        vzeroupper
        ret

        .size   dot, .-dot

        .section        .note.GNU-stack,"",@progbits
