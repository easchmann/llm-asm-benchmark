        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        # zero vectors (VEX-encoded ops also clear upper halves of the destinations)
        vpxor   %ymm15, %ymm15, %ymm15
        vpxor   %ymm0,  %ymm0,  %ymm0   # carry = broadcast(0)

        movq    %rdi, %r8
        andq    $-4, %r8                # elements handled by the vector loop
        xorq    %r9, %r9                # element index
        cmpq    %r8, %r9
        jae     .Ltail

.Lvloop:
        vmovdqu (%rsi,%r9,8), %ymm1     # c = {c0,c1,c2,c3}

        vpermq  $0x93, %ymm1, %ymm2     # {c3, c0, c1, c2}
        vpblendd $0x03, %ymm15, %ymm2, %ymm2
        vpaddq  %ymm2, %ymm1, %ymm3     # {c0, c0+c1, c1+c2, c2+c3}

        vpermq  $0x44, %ymm3, %ymm4     # {b0, b1, b0, b1}
        vpblendd $0x0F, %ymm15, %ymm3, %ymm4
        vpaddq  %ymm4, %ymm3, %ymm3     # {c0, c0+c1, ..+c2, ..+c3}

        vpaddq  %ymm0, %ymm3, %ymm3     # add running total
        vmovdqu %ymm3, (%rdx,%r9,8)

        vpermq  $0xFF, %ymm3, %ymm0     # new running total broadcast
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
