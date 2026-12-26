        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        # ymm15 = zero (for blends), ymm0 = running carry, broadcast(0)
        # (VEX-encoded instruction also clears the upper halves of xmm15/xmm0)
        vpxor   %ymm15, %ymm15, %ymm15
        vpxor   %ymm0,  %ymm0,  %ymm0

        movq    %rdi, %r8
        andq    $-4, %r8                # number of elements handled by vector loop
        xorq    %r9, %r9                # element index
        cmpq    %r8, %r9
        jae     .Ltail

.Lvloop:
        vmovdqu (%rsi,%r9,8), %ymm1     # a = {a0,a1,a2,a3}
                                        # running carry in ymm0 = {c,c,c,c}

        # --- step 1: t = {0,a0,a1,a2}; s = a + t
        vpermq  $0x93, %ymm1, %ymm2     # {a3, a0, a1, a2}
        vpblendd $0x03, %ymm15, %ymm2, %ymm2   # {0, a0, a1, a2}
        vpaddq  %ymm2, %ymm1, %ymm3     # {a0, a0+a1, a1+a2, a2+a3}

        # --- step 2: t = {0,0,s0,s1}; s = s + t
        vperm2i128 $0x01, %ymm3, %ymm3, %ymm4  # {a1+a2, a2+a3, s0, s01}
        vpblendd $0x0F, %ymm15, %ymm4, %ymm4   # {0, 0, s0, s01}
        vpaddq  %ymm4, %ymm3, %ymm3     # {a0, a0+a1, a0+a1+a2, a0+a1+a2+a3}

        # --- add running total, store
        vpaddq  %ymm0, %ymm3, %ymm3     # out values: s0+c, s01+c, s012+c, s0123+c
        vmovdqu %ymm3, (%rdx,%r9,8)

        vpermq  $0xFF, %ymm3, %ymm0     # new running total, broadcast lane3
        addq    $4, %r9
        cmpq    %r8, %r9
        jb      .Lvloop

.Ltail:
        movq    %xmm0, %r11             # scalar running total (0 if n < 4)
.Ltloop:
        cmpq    %rdi, %r9
        jae     .Ldone
        movq    (%rsi,%r9,8), %rax
        addq    %rax, %r11
        movq    %r11, (%rdx,%r9,8)      # out[i] = s
        incq    %r9
        jmp     .Ltloop

.Ldone:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum
