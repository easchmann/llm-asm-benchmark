        .text
        .globl  prefix_sum
        .p2align 4
prefix_sum:
        vpxor   xmm15, xmm15, xmm15     # zero vector for blends
        vpxor   xmm0,  xmm0,  xmm0      # carry = broadcast(0)

        mov     r8, rdi
        and     r8, -4                  # elements processed by the vector loop
        xor     r9, r9                  # element index
        cmp     r9, r8
        jae     .Ltail

.Lvloop:
        vmovdqu ymm1, [rsi + r9*8]      # c = {c0,c1,c2,c3}

        vpermq  ymm2, ymm1, 0x93        # {c3, c0, c1, c2}
        vpblendd ymm2, ymm2, ymm15, 0x03
        vpaddq  ymm3, ymm1, ymm2        # {c0, c0+c1, c1+c2, c2+c3}

        vpermq  ymm4, ymm3, 0x44        # {b0, b1, b0, b1}
        vpblendd ymm4, ymm4, ymm15, 0x0F
        vpaddq  ymm3, ymm3, ymm4        # {c0, c0+c1, c0+c1+c2, c0+c1+c2+c3}

        vpaddq  ymm3, ymm3, ymm0        # + running total
        vmovdqu [rdx + r9*8], ymm3

        vpermq  ymm0, ymm3, 0xFF        # new running total broadcast
        add     r9, 4
        cmp     r9, r8
        jb      .Lvloop

.Ltail:
        movq    r11, xmm0               # scalar running total (0 if none)
.Ltloop:
        cmp     r9, rdi
        jae     .Ldone
        mov     rax, [rsi + r9*8]
        add     r11, rax
        mov     [rdx + r9*8], r11       # out[i] = s
        inc     r9
        jmp     .Ltloop

.Ldone:
        vzeroupper
        ret
