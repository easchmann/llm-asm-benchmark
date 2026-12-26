    .text
    .globl  spark_weno
    .type   spark_weno, @function
# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres, double *qm, double *qp)
# rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
# rcx = qm, r8 = qp
spark_weno:
    movsd   %xmm0, -8(%rsp)          # smalldens (red zone)
    movsd   %xmm1, -16(%rsp)         # smallpres

.Lcell:
    movsd   (%rdx), %xmm7            # f
    xorl    %r9d, %r9d               # v*8

.Lvar:
    movsd   (%rsi,%r9), %xmm2        # s0
    movsd   56(%rsi,%r9), %xmm3      # s1
    movsd   112(%rsi,%r9), %xmm4     # s2
    movsd   168(%rsi,%r9), %xmm5     # s3
    movsd   224(%rsi,%r9), %xmm6     # s4

    # ---- b1 ----
    movapd  %xmm3, %xmm8
    mulsd   .LTWO(%rip), %xmm8
    movapd  %xmm2, %xmm9
    subsd   %xmm8, %xmm9
    addsd   %xmm4, %xmm9             # t
    mulsd   %xmm9, %xmm9
    mulsd   .LC1312(%rip), %xmm9
    movapd  %xmm3, %xmm8
    mulsd   .LFOUR(%rip), %xmm8
    movapd  %xmm2, %xmm10
    subsd   %xmm8, %xmm10
    movapd  %xmm4, %xmm8
    mulsd   .LTHREE(%rip), %xmm8
    addsd   %xmm8, %xmm10            # u
    mulsd   %xmm10, %xmm10
    mulsd   .LQUART(%rip), %xmm10
    addsd   %xmm10, %xmm9            # b1

    # ---- b2 ----
    movapd  %xmm4, %xmm8
    mulsd   .LTWO(%rip), %xmm8
    movapd  %xmm3, %xmm10
    subsd   %xmm8, %xmm10
    addsd   %xmm5, %xmm10            # t
    mulsd   %xmm10, %xmm10
    mulsd   .LC1312(%rip), %xmm10
    movapd  %xmm3, %xmm8
    subsd   %xmm5, %xmm8             # u
    mulsd   %xmm8, %xmm8
    mulsd   .LQUART(%rip), %xmm8
    addsd   %xmm8, %xmm10            # b2

    # ---- b3 ----
    movapd  %xmm5, %xmm8
    mulsd   .LTWO(%rip), %xmm8
    movapd  %xmm4, %xmm11
    subsd   %xmm8, %xmm11
    addsd   %xmm6, %xmm11            # t
    mulsd   %xmm11, %xmm11
    mulsd   .LC1312(%rip), %xmm11
    movapd  %xmm4, %xmm8
    mulsd   .LTHREE(%rip), %xmm8
    movapd  %xmm5, %xmm12
    mulsd   .LFOUR(%rip), %xmm12
    subsd   %xmm12, %xmm8
    addsd   %xmm6, %xmm8             # u
    mulsd   %xmm8, %xmm8
    mulsd   .LQUART(%rip), %xmm8
    addsd   %xmm8, %xmm11            # b3

    # ---- tau ----
    movapd  %xmm9, %xmm12
    subsd   %xmm11, %xmm12
    andpd   .LABS(%rip), %xmm12      # tau

    addsd   .LEPS(%rip), %xmm9
    movapd  %xmm12, %xmm8
    divsd   %xmm9, %xmm8
    addsd   .LONE(%rip), %xmm8
    movapd  %xmm8, %xmm9             # B1

    addsd   .LEPS(%rip), %xmm10
    movapd  %xmm12, %xmm8
    divsd   %xmm10, %xmm8
    addsd   .LONE(%rip), %xmm8
    movapd  %xmm8, %xmm10            # B2

    addsd   .LEPS(%rip), %xmm11
    movapd  %xmm12, %xmm8
    divsd   %xmm11, %xmm8
    addsd   .LONE(%rip), %xmm8
    movapd  %xmm8, %xmm11            # B3

    # ---- up ----
    movapd  %xmm9, %xmm12
    mulsd   .LP1(%rip), %xmm12       # a1
    movapd  %xmm10, %xmm13
    mulsd   .LP6(%rip), %xmm13       # a2
    movapd  %xmm11, %xmm14
    mulsd   .LP3(%rip), %xmm14       # a3
    movapd  %xmm12, %xmm8
    addsd   %xmm13, %xmm8
    addsd   %xmm14, %xmm8
    movsd   .LONE(%rip), %xmm0
    divsd   %xmm8, %xmm0             # inv
    mulsd   %xmm0, %xmm12
    mulsd   %xmm0, %xmm13
    mulsd   %xmm0, %xmm14

    movapd  %xmm2, %xmm8
    mulsd   .LC26(%rip), %xmm8
    movapd  %xmm3, %xmm0
    mulsd   .LCM76(%rip), %xmm0
    addsd   %xmm0, %xmm8
    movapd  %xmm4, %xmm0
    mulsd   .LC116(%rip), %xmm0
    addsd   %xmm0, %xmm8
    mulsd   %xmm12, %xmm8

    movapd  %xmm3, %xmm1
    mulsd   .LCM16(%rip), %xmm1
    movapd  %xmm4, %xmm0
    mulsd   .LC56(%rip), %xmm0
    addsd   %xmm0, %xmm1
    movapd  %xmm5, %xmm0
    mulsd   .LC26(%rip), %xmm0
    addsd   %xmm0, %xmm1
    mulsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm8

    movapd  %xmm4, %xmm1
    mulsd   .LC26(%rip), %xmm1
    movapd  %xmm5, %xmm0
    mulsd   .LC56(%rip), %xmm0
    addsd   %xmm0, %xmm1
    movapd  %xmm6, %xmm0
    mulsd   .LCM16(%rip), %xmm0
    addsd   %xmm0, %xmm1
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm8

    mulsd   %xmm7, %xmm8
    movsd   .LONE(%rip), %xmm0
    subsd   %xmm7, %xmm0
    mulsd   %xmm4, %xmm0
    addsd   %xmm0, %xmm8             # up

    # ---- um ----
    movapd  %xmm9, %xmm12
    mulsd   .LP3(%rip), %xmm12
    movapd  %xmm10, %xmm13
    mulsd   .LP6(%rip), %xmm13
    movapd  %xmm11, %xmm14
    mulsd   .LP1(%rip), %xmm14
    movapd  %xmm12, %xmm15
    addsd   %xmm13, %xmm15
    addsd   %xmm14, %xmm15
    movsd   .LONE(%rip), %xmm0
    divsd   %xmm15, %xmm0
    mulsd   %xmm0, %xmm12
    mulsd   %xmm0, %xmm13
    mulsd   %xmm0, %xmm14

    movapd  %xmm2, %xmm15
    mulsd   .LCM16(%rip), %xmm15
    movapd  %xmm3, %xmm0
    mulsd   .LC56(%rip), %xmm0
    addsd   %xmm0, %xmm15
    movapd  %xmm4, %xmm0
    mulsd   .LC26(%rip), %xmm0
    addsd   %xmm0, %xmm15
    mulsd   %xmm12, %xmm15

    movapd  %xmm3, %xmm1
    mulsd   .LC26(%rip), %xmm1
    movapd  %xmm4, %xmm0
    mulsd   .LC56(%rip), %xmm0
    addsd   %xmm0, %xmm1
    movapd  %xmm5, %xmm0
    mulsd   .LCM16(%rip), %xmm0
    addsd   %xmm0, %xmm1
    mulsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm15

    movapd  %xmm4, %xmm1
    mulsd   .LC116(%rip), %xmm1
    movapd  %xmm5, %xmm0
    mulsd   .LCM76(%rip), %xmm0
    addsd   %xmm0, %xmm1
    movapd  %xmm6, %xmm0
    mulsd   .LC26(%rip), %xmm0
    addsd   %xmm0, %xmm1
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm15

    mulsd   %xmm7, %xmm15
    movsd   .LONE(%rip), %xmm0
    subsd   %xmm7, %xmm0
    mulsd   %xmm4, %xmm0
    addsd   %xmm0, %xmm15            # um

    # ---- monotonicity check ----
    movapd  %xmm8, %xmm0
    subsd   %xmm4, %xmm0
    movapd  %xmm4, %xmm1
    subsd   %xmm15, %xmm1
    mulsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm0, %xmm1             # 0 >= prod ?
    jb      .Lstore                  # taken if prod > 0 or unordered
    movapd  %xmm4, %xmm8
    movapd  %xmm4, %xmm15
.Lstore:
    movsd   %xmm8, (%r8,%r9)
    movsd   %xmm15, (%rcx,%r9)

    addq    $8, %r9
    cmpq    $56, %r9
    jne     .Lvar

    # ---- floors ----
    movsd   -8(%rsp), %xmm0
    movsd   (%r8), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8)
    movsd   -16(%rsp), %xmm0
    movsd   32(%r8), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r8)
    movsd   -8(%rsp), %xmm0
    movsd   (%rcx), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%rcx)
    movsd   -16(%rsp), %xmm0
    movsd   32(%rcx), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rcx)

    addq    $56, %rsi
    addq    $8, %rdx
    addq    $56, %rcx
    addq    $56, %r8
    decq    %rdi
    jnz     .Lcell
    ret
    .size   spark_weno, .-spark_weno

    .section .rodata
    .align 16
.LABS:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
.LTWO:   .double 2.0
.LFOUR:  .double 4.0
.LTHREE: .double 3.0
.LQUART: .double 0.25
.LONE:   .double 1.0
.LEPS:   .double 1e-36
.LP1:    .double 0.1
.LP6:    .double 0.6
.LP3:    .double 0.3
.LC1312: .double 1.0833333333333333
.LC26:   .double 0.33333333333333331
.LCM76:  .double -1.1666666666666667
.LC116:  .double 1.8333333333333333
.LCM16:  .double -0.16666666666666666
.LC56:   .double 0.83333333333333337
    .section .note.GNU-stack,"",@progbits
