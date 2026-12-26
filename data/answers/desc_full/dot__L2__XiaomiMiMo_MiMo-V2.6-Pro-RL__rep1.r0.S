        .text
        .globl  dot
        .type   dot, @function
dot:
        # System V AMD64:  rdi = n, rsi = x, rdx = y ; result returned in xmm0
        # n >= 1 is guaranteed, but the code is also correct for n == 0.

        # Four vector accumulators (4 doubles each) plus a scalar remainder pool.
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm6, %xmm6, %xmm6

        movq    %rdi, %rcx
        shrq    $4, %rcx                # number of 16-element blocks
        je      .Lrest

        .p2align 4
.Lloop16:
        vmovupd         (%rsi),   %ymm4
        vmovupd         (%rdx),   %ymm5
        vmulpd          %ymm5, %ymm4, %ymm6
        vaddpd          %ymm6, %ymm0, %ymm0
        vmovupd       32(%rsi),   %ymm4
        vmovupd       32(%rdx),   %ymm5
        vmulpd          %ymm5, %ymm4, %ymm6
        vaddpd          %ymm6, %ymm1, %ymm1
        vmovupd       64(%rsi),   %ymm4
        vmovupd       64(%rdx),   %ymm5
        vmulpd          %ymm5, %ymm4, %ymm6
        vaddpd          %ymm6, %ymm2, %ymm2
        vmovupd       96(%rsi),   %ymm4
        vmovupd       96(%rdx),   %ymm5
        vmulpd          %ymm5, %ymm4, %ymm6
        vaddpd          %ymm6, %ymm3, %ymm3
        addq            $128, %rsi
        addq            $128, %rdx
        decq            %rcx
        jne             .Lloop16

.Lrest:
        movq    %rdi, %rcx
        andq    $15, %rcx               # elements left over (0..15)

        # process remaining full groups of 4 doubles (at most three such groups)
        .p2align 4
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
        vaddsd   %xmm7, %xmm6, %xmm6
        addq     $8, %rsi
        addq     $8, %rdx
        decq     %rcx
        jne      .Ltail_loop

.Lreduce:
        # combine the four 4-lane accumulators to a single scalar
        vaddpd          %ymm1, %ymm0, %ymm0
        vaddpd          %ymm3, %ymm2, %ymm2
        vaddpd          %ymm2, %ymm0, %ymm0
        vextractf128    $1, %ymm0, %xmm1
        vaddpd          %xmm1, %xmm0, %xmm0     # low half: two partial sums
        vpermilpd       $1, %xmm0, %xmm1
        vaddsd          %xmm1, %xmm0, %xmm0
        vaddsd          %xmm6, %xmm0, %xmm0     # add scalar remainder pool
        vzeroupper
        ret

        .size   dot, .-dot

        .section        .note.GNU-stack,"",@progbits
