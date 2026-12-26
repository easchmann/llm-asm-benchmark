# spark_weno: x86-64 SysV, AT&T syntax, scalar SSE2
# rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
# rcx = qm, r8 = qp

        .section .rodata
        .align 16
.Labsmask:  .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
.LC4:       .double 4.0
.LC3:       .double 3.0
.LC1312:    .quad 0x3FF1555555555555        # 13/12
.LC025:     .double 0.25
.LEPS:      .double 1e-36
.LONE:      .double 1.0
.LC01:      .double 0.1
.LC03:      .double 0.3
.LC06:      .double 0.6
.LC26:      .quad 0x3FD5555555555555        # 2/6
.LCm76:     .quad 0xBFF2AAAAAAAAAAAB        # -7/6
.LC116:     .quad 0x3FFD555555555555        # 11/6
.LCm16:     .quad 0xBFC5555555555555        # -1/6
.LC56:      .quad 0x3FEAAAAAAAAAAAAB        # 5/6

        .text
        .globl spark_weno
        .type spark_weno, @function
spark_weno:
        testq   %rdi, %rdi
        jle     .Ldone
        movapd  %xmm0, %xmm14           # smalldens
        movapd  %xmm1, %xmm15           # smallpres
        xorq    %r9, %r9                # i
.Louter:
        movsd   (%rdx,%r9,8), %xmm13    # f
        xorq    %r10, %r10              # v
.Linner:
        movsd   (%rsi,%r10,8), %xmm2    # s0
        movsd   56(%rsi,%r10,8), %xmm3  # s1
        movsd   112(%rsi,%r10,8), %xmm4 # s2
        movsd   168(%rsi,%r10,8), %xmm5 # s3
        movsd   224(%rsi,%r10,8), %xmm6 # s4

        # ---- b1 ----
        movapd  %xmm3, %xmm7
        addsd   %xmm7, %xmm7            # 2*s1
        movapd  %xmm2, %xmm8
        subsd   %xmm7, %xmm8
        addsd   %xmm4, %xmm8            # t
        movsd   .LC4(%rip), %xmm9
        mulsd   %xmm3, %xmm9            # 4*s1
        movapd  %xmm2, %xmm10
        subsd   %xmm9, %xmm10
        movsd   .LC3(%rip), %xmm9
        mulsd   %xmm4, %xmm9            # 3*s2
        addsd   %xmm9, %xmm10           # u
        mulsd   %xmm8, %xmm8
        mulsd   .LC1312(%rip), %xmm8
        mulsd   %xmm10, %xmm10
        mulsd   .LC025(%rip), %xmm10
        addsd   %xmm10, %xmm8           # b1

        # ---- b2 ----
        movapd  %xmm4, %xmm7
        addsd   %xmm7, %xmm7            # 2*s2
        movapd  %xmm3, %xmm9
        subsd   %xmm7, %xmm9
        addsd   %xmm5, %xmm9            # t
        movapd  %xmm3, %xmm10
        subsd   %xmm5, %xmm10           # u
        mulsd   %xmm9, %xmm9
        mulsd   .LC1312(%rip), %xmm9
        mulsd   %xmm10, %xmm10
        mulsd   .LC025(%rip), %xmm10
        addsd   %xmm10, %xmm9           # b2

        # ---- b3 ----
        movapd  %xmm5, %xmm7
        addsd   %xmm7, %xmm7            # 2*s3
        movapd  %xmm4, %xmm10
        subsd   %xmm7, %xmm10
        addsd   %xmm6, %xmm10           # t
        movsd   .LC3(%rip), %xmm11
        mulsd   %xmm4, %xmm11           # 3*s2
        movsd   .LC4(%rip), %xmm7
        mulsd   %xmm5, %xmm7            # 4*s3
        subsd   %xmm7, %xmm11
        addsd   %xmm6, %xmm11           # u
        mulsd   %xmm10, %xmm10
        mulsd   .LC1312(%rip), %xmm10
        mulsd   %xmm11, %xmm11
        mulsd   .LC025(%rip), %xmm11
        addsd   %xmm11, %xmm10          # b3

        # ---- tau ----
        movapd  %xmm8, %xmm7
        subsd   %xmm10, %xmm7
        andpd   .Labsmask(%rip), %xmm7  # tau

        addsd   .LEPS(%rip), %xmm8
        movapd  %xmm7, %xmm11
        divsd   %xmm8, %xmm11
        addsd   .LONE(%rip), %xmm11     # B1

        addsd   .LEPS(%rip), %xmm9
        movapd  %xmm7, %xmm12
        divsd   %xmm9, %xmm12
        addsd   .LONE(%rip), %xmm12     # B2

        addsd   .LEPS(%rip), %xmm10
        movapd  %xmm7, %xmm8
        divsd   %xmm10, %xmm8
        addsd   .LONE(%rip), %xmm8      # B3

        # ---- up ----
        movsd   .LC01(%rip), %xmm9
        mulsd   %xmm11, %xmm9           # a1
        movsd   .LC06(%rip), %xmm10
        mulsd   %xmm12, %xmm10          # a2
        movsd   .LC03(%rip), %xmm7
        mulsd   %xmm8, %xmm7            # a3
        movapd  %xmm9, %xmm0
        addsd   %xmm10, %xmm0
        addsd   %xmm7, %xmm0
        movsd   .LONE(%rip), %xmm1
        divsd   %xmm0, %xmm1            # inv
        mulsd   %xmm1, %xmm9
        mulsd   %xmm1, %xmm10
        mulsd   %xmm1, %xmm7

        movsd   .LC26(%rip), %xmm0
        mulsd   %xmm2, %xmm0
        movsd   .LCm76(%rip), %xmm1
        mulsd   %xmm3, %xmm1
        addsd   %xmm1, %xmm0
        movsd   .LC116(%rip), %xmm1
        mulsd   %xmm4, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   %xmm0, %xmm9

        movsd   .LCm16(%rip), %xmm0
        mulsd   %xmm3, %xmm0
        movsd   .LC56(%rip), %xmm1
        mulsd   %xmm4, %xmm1
        addsd   %xmm1, %xmm0
        movsd   .LC26(%rip), %xmm1
        mulsd   %xmm5, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   %xmm0, %xmm10

        movsd   .LC26(%rip), %xmm0
        mulsd   %xmm4, %xmm0
        movsd   .LC56(%rip), %xmm1
        mulsd   %xmm5, %xmm1
        addsd   %xmm1, %xmm0
        movsd   .LCm16(%rip), %xmm1
        mulsd   %xmm6, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   %xmm0, %xmm7

        addsd   %xmm10, %xmm9
        addsd   %xmm7, %xmm9            # up
        mulsd   %xmm13, %xmm9
        movsd   .LONE(%rip), %xmm0
        subsd   %xmm13, %xmm0
        mulsd   %xmm4, %xmm0
        addsd   %xmm0, %xmm9            # up blended

        # ---- um ----
        mulsd   .LC03(%rip), %xmm11     # a1
        mulsd   .LC06(%rip), %xmm12     # a2
        mulsd   .LC01(%rip), %xmm8      # a3
        movapd  %xmm11, %xmm0
        addsd   %xmm12, %xmm0
        addsd   %xmm8, %xmm0
        movsd   .LONE(%rip), %xmm1
        divsd   %xmm0, %xmm1            # inv
        mulsd   %xmm1, %xmm11
        mulsd   %xmm1, %xmm12
        mulsd   %xmm1, %xmm8

        movsd   .LCm16(%rip), %xmm0
        mulsd   %xmm2, %xmm0
        movsd   .LC56(%rip), %xmm1
        mulsd   %xmm3, %xmm1
        addsd   %xmm1, %xmm0
        movsd   .LC26(%rip), %xmm1
        mulsd   %xmm4, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   %xmm0, %xmm11

        movsd   .LC26(%rip), %xmm0
        mulsd   %xmm3, %xmm0
        movsd   .LC56(%rip), %xmm1
        mulsd   %xmm4, %xmm1
        addsd   %xmm1, %xmm0
        movsd   .LCm16(%rip), %xmm1
        mulsd   %xmm5, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   %xmm0, %xmm12

        movsd   .LC116(%rip), %xmm0
        mulsd   %xmm4, %xmm0
        movsd   .LCm76(%rip), %xmm1
        mulsd   %xmm5, %xmm1
        addsd   %xmm1, %xmm0
        movsd   .LC26(%rip), %xmm1
        mulsd   %xmm6, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   %xmm0, %xmm8

        addsd   %xmm12, %xmm11
        addsd   %xmm8, %xmm11           # um
        mulsd   %xmm13, %xmm11
        movsd   .LONE(%rip), %xmm0
        subsd   %xmm13, %xmm0
        mulsd   %xmm4, %xmm0
        addsd   %xmm0, %xmm11           # um blended

        # ---- extremum check ----
        movapd  %xmm9, %xmm0
        subsd   %xmm4, %xmm0            # up - s2
        movapd  %xmm4, %xmm1
        subsd   %xmm11, %xmm1           # s2 - um
        mulsd   %xmm1, %xmm0
        xorpd   %xmm7, %xmm7
        ucomisd %xmm0, %xmm7            # compare 0 with prod
        jb      .Lstore                 # 0 < prod (or NaN): keep
        movapd  %xmm4, %xmm9
        movapd  %xmm4, %xmm11
.Lstore:
        movsd   %xmm9, (%r8,%r10,8)
        movsd   %xmm11, (%rcx,%r10,8)

        incq    %r10
        cmpq    $7, %r10
        jne     .Linner

        # ---- floors ----
        movapd  %xmm14, %xmm0
        maxsd   0(%r8), %xmm0
        movsd   %xmm0, 0(%r8)
        movapd  %xmm15, %xmm0
        maxsd   32(%r8), %xmm0
        movsd   %xmm0, 32(%r8)
        movapd  %xmm14, %xmm0
        maxsd   0(%rcx), %xmm0
        movsd   %xmm0, 0(%rcx)
        movapd  %xmm15, %xmm0
        maxsd   32(%rcx), %xmm0
        movsd   %xmm0, 32(%rcx)

        addq    $56, %rsi
        addq    $56, %rcx
        addq    $56, %r8
        incq    %r9
        cmpq    %rdi, %r9
        jne     .Louter
.Ldone:
        ret
        .size spark_weno, .-spark_weno
        .section .note.GNU-stack,"",@progbits
