# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres, double *qm, double *qp)
# rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
# rcx = qm, r8 = qp

        .section .rodata
        .align 8
.LTWO:   .double 2.0
.LTHREE: .double 3.0
.LFOUR:  .double 4.0
.LONE:   .double 1.0
.LC1312: .double 1.0833333333333333          # 13/12
.LQ25:   .double 0.25
.LEPS:   .double 1e-36
.LP1:    .double 0.1
.LP3:    .double 0.3
.LP6:    .double 0.6
.LC26:   .double 0.33333333333333331         # 2/6
.LCM76:  .double -1.1666666666666667         # -7/6
.LC116:  .double 1.8333333333333333          # 11/6
.LCM16:  .double -0.16666666666666666        # -1/6
.LC56:   .double 0.83333333333333337         # 5/6
        .align 16
.LABS:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff

        .text
        .globl spark_weno
        .type spark_weno, @function
spark_weno:
        testq   %rdi, %rdi
        jle     .Ldone
        movq    %rsi, %r10              # pointer to cell i-2

.Lcell:
        movsd   (%rdx), %xmm15          # f
        xorq    %r11, %r11              # byte offset of variable v

.Lvar:
        movsd   (%r10,%r11), %xmm2      # s0
        movsd   56(%r10,%r11), %xmm3    # s1
        movsd   112(%r10,%r11), %xmm4   # s2
        movsd   168(%r10,%r11), %xmm5   # s3
        movsd   224(%r10,%r11), %xmm6   # s4

        # ---- b1 ----
        movapd  %xmm3, %xmm7
        mulsd   .LTWO(%rip), %xmm7
        movapd  %xmm2, %xmm8
        subsd   %xmm7, %xmm8
        addsd   %xmm4, %xmm8            # t
        movapd  %xmm3, %xmm11
        mulsd   .LFOUR(%rip), %xmm11
        movapd  %xmm2, %xmm12
        subsd   %xmm11, %xmm12
        movapd  %xmm4, %xmm11
        mulsd   .LTHREE(%rip), %xmm11
        addsd   %xmm11, %xmm12          # u
        mulsd   %xmm8, %xmm8
        mulsd   .LC1312(%rip), %xmm8
        mulsd   %xmm12, %xmm12
        mulsd   .LQ25(%rip), %xmm12
        addsd   %xmm12, %xmm8           # b1

        # ---- b2 ----
        movapd  %xmm4, %xmm7
        mulsd   .LTWO(%rip), %xmm7
        movapd  %xmm3, %xmm9
        subsd   %xmm7, %xmm9
        addsd   %xmm5, %xmm9            # t
        movapd  %xmm3, %xmm12
        subsd   %xmm5, %xmm12           # u
        mulsd   %xmm9, %xmm9
        mulsd   .LC1312(%rip), %xmm9
        mulsd   %xmm12, %xmm12
        mulsd   .LQ25(%rip), %xmm12
        addsd   %xmm12, %xmm9           # b2

        # ---- b3 ----
        movapd  %xmm5, %xmm7
        mulsd   .LTWO(%rip), %xmm7
        movapd  %xmm4, %xmm10
        subsd   %xmm7, %xmm10
        addsd   %xmm6, %xmm10           # t
        movapd  %xmm4, %xmm12
        mulsd   .LTHREE(%rip), %xmm12
        movapd  %xmm5, %xmm11
        mulsd   .LFOUR(%rip), %xmm11
        subsd   %xmm11, %xmm12
        addsd   %xmm6, %xmm12           # u
        mulsd   %xmm10, %xmm10
        mulsd   .LC1312(%rip), %xmm10
        mulsd   %xmm12, %xmm12
        mulsd   .LQ25(%rip), %xmm12
        addsd   %xmm12, %xmm10          # b3

        # ---- tau ----
        movapd  %xmm8, %xmm11
        subsd   %xmm10, %xmm11
        andpd   .LABS(%rip), %xmm11     # tau

        movapd  %xmm8, %xmm12
        addsd   .LEPS(%rip), %xmm12
        movapd  %xmm11, %xmm13
        divsd   %xmm12, %xmm13
        movsd   .LONE(%rip), %xmm8
        addsd   %xmm13, %xmm8           # b1 = 1 + tau/(b1+eps)

        movapd  %xmm9, %xmm12
        addsd   .LEPS(%rip), %xmm12
        movapd  %xmm11, %xmm13
        divsd   %xmm12, %xmm13
        movsd   .LONE(%rip), %xmm9
        addsd   %xmm13, %xmm9           # b2

        movapd  %xmm10, %xmm12
        addsd   .LEPS(%rip), %xmm12
        movapd  %xmm11, %xmm13
        divsd   %xmm12, %xmm13
        movsd   .LONE(%rip), %xmm10
        addsd   %xmm13, %xmm10          # b3

        # ---- up ----
        movsd   .LP1(%rip), %xmm7
        mulsd   %xmm8, %xmm7            # a1
        movsd   .LP6(%rip), %xmm11
        mulsd   %xmm9, %xmm11           # a2
        movsd   .LP3(%rip), %xmm12
        mulsd   %xmm10, %xmm12          # a3
        movapd  %xmm7, %xmm13
        addsd   %xmm11, %xmm13
        addsd   %xmm12, %xmm13
        movsd   .LONE(%rip), %xmm14
        divsd   %xmm13, %xmm14          # inv
        mulsd   %xmm14, %xmm7           # inv*a1
        mulsd   %xmm14, %xmm11          # inv*a2
        mulsd   %xmm14, %xmm12          # inv*a3

        movsd   .LC26(%rip), %xmm13
        mulsd   %xmm2, %xmm13
        movsd   .LCM76(%rip), %xmm14
        mulsd   %xmm3, %xmm14
        addsd   %xmm14, %xmm13
        movsd   .LC116(%rip), %xmm14
        mulsd   %xmm4, %xmm14
        addsd   %xmm14, %xmm13
        mulsd   %xmm13, %xmm7           # term1

        movsd   .LCM16(%rip), %xmm13
        mulsd   %xmm3, %xmm13
        movsd   .LC56(%rip), %xmm14
        mulsd   %xmm4, %xmm14
        addsd   %xmm14, %xmm13
        movsd   .LC26(%rip), %xmm14
        mulsd   %xmm5, %xmm14
        addsd   %xmm14, %xmm13
        mulsd   %xmm13, %xmm11
        addsd   %xmm11, %xmm7

        movsd   .LC26(%rip), %xmm13
        mulsd   %xmm4, %xmm13
        movsd   .LC56(%rip), %xmm14
        mulsd   %xmm5, %xmm14
        addsd   %xmm14, %xmm13
        movsd   .LCM16(%rip), %xmm14
        mulsd   %xmm6, %xmm14
        addsd   %xmm14, %xmm13
        mulsd   %xmm13, %xmm12
        addsd   %xmm12, %xmm7           # up

        mulsd   %xmm15, %xmm7
        movsd   .LONE(%rip), %xmm14
        subsd   %xmm15, %xmm14
        mulsd   %xmm4, %xmm14
        addsd   %xmm14, %xmm7           # up = f*up + (1-f)*s2

        # ---- um ----
        mulsd   .LP3(%rip), %xmm8       # a1
        mulsd   .LP6(%rip), %xmm9       # a2
        mulsd   .LP1(%rip), %xmm10      # a3
        movapd  %xmm8, %xmm11
        addsd   %xmm9, %xmm11
        addsd   %xmm10, %xmm11
        movsd   .LONE(%rip), %xmm12
        divsd   %xmm11, %xmm12          # inv
        mulsd   %xmm12, %xmm8
        mulsd   %xmm12, %xmm9
        mulsd   %xmm12, %xmm10

        movsd   .LCM16(%rip), %xmm11
        mulsd   %xmm2, %xmm11
        movsd   .LC56(%rip), %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm11
        movsd   .LC26(%rip), %xmm12
        mulsd   %xmm4, %xmm12
        addsd   %xmm12, %xmm11
        mulsd   %xmm11, %xmm8

        movsd   .LC26(%rip), %xmm11
        mulsd   %xmm3, %xmm11
        movsd   .LC56(%rip), %xmm12
        mulsd   %xmm4, %xmm12
        addsd   %xmm12, %xmm11
        movsd   .LCM16(%rip), %xmm12
        mulsd   %xmm5, %xmm12
        addsd   %xmm12, %xmm11
        mulsd   %xmm11, %xmm9
        addsd   %xmm9, %xmm8

        movsd   .LC116(%rip), %xmm11
        mulsd   %xmm4, %xmm11
        movsd   .LCM76(%rip), %xmm12
        mulsd   %xmm5, %xmm12
        addsd   %xmm12, %xmm11
        movsd   .LC26(%rip), %xmm12
        mulsd   %xmm6, %xmm12
        addsd   %xmm12, %xmm11
        mulsd   %xmm11, %xmm10
        addsd   %xmm10, %xmm8           # um

        mulsd   %xmm15, %xmm8
        movsd   .LONE(%rip), %xmm14
        subsd   %xmm15, %xmm14
        mulsd   %xmm4, %xmm14
        addsd   %xmm14, %xmm8           # um = f*um + (1-f)*s2

        # ---- monotonicity check ----
        movapd  %xmm7, %xmm11
        subsd   %xmm4, %xmm11
        movapd  %xmm4, %xmm12
        subsd   %xmm8, %xmm12
        mulsd   %xmm12, %xmm11
        xorpd   %xmm13, %xmm13
        ucomisd %xmm11, %xmm13          # compare 0 with prod
        jb      .Lkeep                  # 0 < prod, or unordered
        movapd  %xmm4, %xmm7
        movapd  %xmm4, %xmm8
.Lkeep:
        movsd   %xmm7, (%r8,%r11)       # qp
        movsd   %xmm8, (%rcx,%r11)      # qm

        addq    $8, %r11
        cmpq    $56, %r11
        jne     .Lvar

        # ---- floors ----
        movapd  %xmm0, %xmm11
        maxsd   (%r8), %xmm11
        movsd   %xmm11, (%r8)
        movapd  %xmm1, %xmm11
        maxsd   32(%r8), %xmm11
        movsd   %xmm11, 32(%r8)
        movapd  %xmm0, %xmm11
        maxsd   (%rcx), %xmm11
        movsd   %xmm11, (%rcx)
        movapd  %xmm1, %xmm11
        maxsd   32(%rcx), %xmm11
        movsd   %xmm11, 32(%rcx)

        addq    $56, %r10
        addq    $56, %rcx
        addq    $56, %r8
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lcell

.Ldone:
        ret
        .size spark_weno, .-spark_weno
        .section .note.GNU-stack,"",@progbits
