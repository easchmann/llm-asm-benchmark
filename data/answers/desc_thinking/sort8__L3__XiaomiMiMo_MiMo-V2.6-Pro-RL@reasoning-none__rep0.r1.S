    .text
    .globl sort8
    .type sort8, @function
sort8:
    # Arguments: n = %rdi, a = %rsi
    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:

    # Load 8 elements each broadcasted to their own YMM register (AVX2).
    vpbroadcastq  0(%rsi), %ymm0
    vpbroadcastq  8(%rsi), %ymm1
    vpbroadcastq 16(%rsi), %ymm2
    vpbroadcastq 24(%rsi), %ymm3
    vpbroadcastq 32(%rsi), %ymm4
    vpbroadcastq 40(%rsi), %ymm5
    vpbroadcastq 48(%rsi), %ymm6
    vpbroadcastq 56(%rsi), %ymm7

    # ----- Swap macro logic (explicit; no comment-only syntax errors) -----
    # Each CMPXCHG block computes:
    #   mask  = (A > B) per lane using vpcmpgtq (A,B)
    #   min   = blend(select=B if mask else A)
    #   max   = blend(select=A if mask else B)
    #   then writes back into A (min) and B (max).

    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    vpcmpgtq  %ymm1, %ymm0, %ymm8
    vblendvpd %ymm8, %ymm1, %ymm0, %ymm9
    vblendvpd %ymm8, %ymm0, %ymm1, %ymm10
    vmovdqa   %ymm9,  %ymm0
    vmovdqa   %ymm10, %ymm1

    vpcmpgtq  %ymm3, %ymm2, %ymm8
    vblendvpd %ymm8, %ymm3, %ymm2, %ymm9
    vblendvpd %ymm8, %ymm2, %ymm3, %ymm10
    vmovdqa   %ymm9,  %ymm2
    vmovdqa   %ymm10, %ymm3

    vpcmpgtq  %ymm5, %ymm4, %ymm8
    vblendvpd %ymm8, %ymm5, %ymm4, %ymm9
    vblendvpd %ymm8, %ymm4, %ymm5, %ymm10
    vmovdqa   %ymm9,  %ymm4
    vmovdqa   %ymm10, %ymm5

    vpcmpgtq  %ymm7, %ymm6, %ymm8
    vblendvpd %ymm8, %ymm7, %ymm6, %ymm9
    vblendvpd %ymm8, %ymm6, %ymm7, %ymm10
    vmovdqa   %ymm9,  %ymm6
    vmovdqa   %ymm10, %ymm7

    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    vpcmpgtq  %ymm2, %ymm0, %ymm8
    vblendvpd %ymm8, %ymm2, %ymm0, %ymm9
    vblendvpd %ymm8, %ymm0, %ymm2, %ymm10
    vmovdqa   %ymm9,  %ymm0
    vmovdqa   %ymm10, %ymm2

    vpcmpgtq  %ymm3, %ymm1, %ymm8
    vblendvpd %ymm8, %ymm3, %ymm1, %ymm9
    vblendvpd %ymm8, %ymm1, %ymm3, %ymm10
    vmovdqa   %ymm9,  %ymm1
    vmovdqa   %ymm10, %ymm3

    vpcmpgtq  %ymm6, %ymm4, %ymm8
    vblendvpd %ymm8, %ymm6, %ymm4, %ymm9
    vblendvpd %ymm8, %ymm4, %ymm6, %ymm10
    vmovdqa   %ymm9,  %ymm4
    vmovdqa   %ymm10, %ymm6

    vpcmpgtq  %ymm7, %ymm5, %ymm8
    vblendvpd %ymm8, %ymm7, %ymm5, %ymm9
    vblendvpd %ymm8, %ymm5, %ymm7, %ymm10
    vmovdqa   %ymm9,  %ymm5
    vmovdqa   %ymm10, %ymm7

    # Stage 3: (1,2), (5,6), (0,4), (3,7)
    vpcmpgtq  %ymm2, %ymm1, %ymm8
    vblendvpd %ymm8, %ymm2, %ymm1, %ymm9
    vblendvpd %ymm8, %ymm1, %ymm2, %ymm10
    vmovdqa   %ymm9,  %ymm1
    vmovdqa   %ymm10, %ymm2

    vpcmpgtq  %ymm6, %ymm5, %ymm8
    vblendvpd %ymm8, %ymm6, %ymm5, %ymm9
    vblendvpd %ymm8, %ymm5, %ymm6, %ymm10
    vmovdqa   %ymm9,  %ymm5
    vmovdqa   %ymm10, %ymm6

    vpcmpgtq  %ymm4, %ymm0, %ymm8
    vblendvpd %ymm8, %ymm4, %ymm0, %ymm9
    vblendvpd %ymm8, %ymm0, %ymm4, %ymm10
    vmovdqa   %ymm9,  %ymm0
    vmovdqa   %ymm10, %ymm4

    vpcmpgtq  %ymm7, %ymm3, %ymm8
    vblendvpd %ymm8, %ymm7, %ymm3, %ymm9
    vblendvpd %ymm8, %ymm3, %ymm7, %ymm10
    vmovdqa   %ymm9,  %ymm3
    vmovdqa   %ymm10, %ymm7

    # Stage 4: (1,5), (2,6)
    vpcmpgtq  %ymm5, %ymm1, %ymm8
    vblendvpd %ymm8, %ymm5, %ymm1, %ymm9
    vblendvpd %ymm8, %ymm1, %ymm5, %ymm10
    vmovdqa   %ymm9,  %ymm1
    vmovdqa   %ymm10, %ymm5

    vpcmpgtq  %ymm6, %ymm2, %ymm8
    vblendvpd %ymm8, %ymm6, %ymm2, %ymm9
    vblendvpd %ymm8, %ymm2, %ymm6, %ymm10
    vmovdqa   %ymm9,  %ymm2
    vmovdqa   %ymm10, %ymm6

    # Stage 5: (1,4), (3,6)
    vpcmpgtq  %ymm4, %ymm1, %ymm8
    vblendvpd %ymm8, %ymm4, %ymm1, %ymm9
    vblendvpd %ymm8, %ymm1, %ymm4, %ymm10
    vmovdqa   %ymm9,  %ymm1
    vmovdqa   %ymm10, %ymm4

    vpcmpgtq  %ymm6, %ymm3, %ymm8
    vblendvpd %ymm8, %ymm6, %ymm3, %ymm9
    vblendvpd %ymm8, %ymm3, %ymm6, %ymm10
    vmovdqa   %ymm9,  %ymm3
    vmovdqa   %ymm10, %ymm6

    # Stage 6: (2,4), (3,5)
    vpcmpgtq  %ymm4, %ymm2, %ymm8
    vblendvpd %ymm8, %ymm4, %ymm2, %ymm9
    vblendvpd %ymm8, %ymm2, %ymm4, %ymm10
    vmovdqa   %ymm9,  %ymm2
    vmovdqa   %ymm10, %ymm4

    vpcmpgtq  %ymm5, %ymm3, %ymm8
    vblendvpd %ymm8, %ymm5, %ymm3, %ymm9
    vblendvpd %ymm8, %ymm3, %ymm5, %ymm10
    vmovdqa   %ymm9,  %ymm3
    vmovdqa   %ymm10, %ymm5

    # Stage 7: (3,4)
    vpcmpgtq  %ymm4, %ymm3, %ymm8
    vblendvpd %ymm8, %ymm4, %ymm3, %ymm9
    vblendvpd %ymm8, %ymm3, %ymm4, %ymm10
    vmovdqa   %ymm9,  %ymm3
    vmovdqa   %ymm10, %ymm4

    # Store the sorted 8 elements
    vmovq   %xmm0,  0(%rsi)
    vmovq   %xmm1,  8(%rsi)
    vmovq   %xmm2, 16(%rsi)
    vmovq   %xmm3, 24(%rsi)
    vmovq   %xmm4, 32(%rsi)
    vmovq   %xmm5, 40(%rsi)
    vmovq   %xmm6, 48(%rsi)
    vmovq   %xmm7, 56(%rsi)

    # Advance and loop
    addq    $64, %rsi
    subq    $8, %rdi
    jg      .Lloop

.Ldone:
    vzeroupper
    ret

    .size sort8, .-sort8
