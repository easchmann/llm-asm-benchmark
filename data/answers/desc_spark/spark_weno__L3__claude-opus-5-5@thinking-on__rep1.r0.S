    .text
    .globl spark_weno
    .type spark_weno, @function
# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres, double *qm, double *qp)
# rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp
spark_weno:
    testq   %rdi, %rdi
    jle     .Ldone
    xorq    %r9, %r9                 # i
    movq    %rsi, %r10               # pointer to cell i-2 in q
.Lcell:
    movsd   (%rdx,%r9,8), %xmm15     # f
    movsd   .Lone(%rip), %xmm14
    subsd   %xmm15, %xmm14           # 1-f
    xorq    %r11, %r11               # v
.Lvar:
    leaq    (%r10,%r11,8), %rax
    movsd   0(%rax), %xmm2           # s0
    movsd   56(%rax), %xmm3          # s1
    movsd   112(%rax), %xmm4         # s2
    movsd   168(%rax), %xmm5         # s3
    movsd   224(%rax), %xmm6         # s4

    # b1
    movapd  %xmm2, %xmm7
    subsd   %xmm3, %xmm7
    subsd   %xmm3, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .Lc13_12(%rip), %xmm7
    movsd   .Lc4(%rip), %xmm8
    mulsd   %xmm3, %xmm8             # 4 s1
    movsd   .Lc3(%rip), %xmm9
    mulsd   %xmm4, %xmm9             # 3 s2
    subsd   %xmm8, %xmm9
    addsd   %xmm2, %xmm9             # s0 - 4s1 + 3s2
    mulsd   %xmm9, %xmm9
    mulsd   .Lquarter(%rip), %xmm9
    addsd   %xmm9, %xmm7             # b1

    # b2
    movapd  %xmm3, %xmm8
    subsd   %xmm4, %xmm8
    subsd   %xmm4, %xmm8
    addsd   %xmm5, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .Lc13_12(%rip), %xmm8
    movapd  %xmm3, %xmm9
    subsd   %xmm5, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   .Lquarter(%rip), %xmm9
    addsd   %xmm9, %xmm8             # b2

    # b3
    movapd  %xmm4, %xmm9
    subsd   %xmm5, %xmm9
    subsd   %xmm5, %xmm9
    addsd   %xmm6, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   .Lc13_12(%rip), %xmm9
    movsd   .Lc3(%rip), %xmm10
    mulsd   %xmm4, %xmm10            # 3 s2
    movsd   .Lc4(%rip), %xmm11
    mulsd   %xmm5, %xmm11            # 4 s3
    subsd   %xmm11, %xmm10
    addsd   %xmm6, %xmm10
    mulsd   %xmm10, %xmm10
    mulsd   .Lquarter(%rip), %xmm10
    addsd   %xmm10, %xmm9            # b3

    # tau
    movapd  %xmm7, %xmm10
    subsd   %xmm9, %xmm10
    andpd   .Labsmask(%rip), %xmm10  # tau

    # c1, c2, c3
    addsd   .Leps(%rip), %xmm7
    movapd  %xmm10, %xmm11
    divsd   %xmm7, %xmm11
    addsd   .Lone(%rip), %xmm11      # c1
    addsd   .Leps(%rip), %xmm8
    movapd  %xmm10, %xmm12
    divsd   %xmm8, %xmm12
    addsd   .Lone(%rip), %xmm12      # c2
    addsd   .Leps(%rip), %xmm9
    movapd  %xmm10, %xmm13
    divsd   %xmm9, %xmm13
    addsd   .Lone(%rip), %xmm13      # c3

    # ---- right face ----
    # p1 = (2s0 - 7s1 + 11s2)/6
    movapd  %xmm2, %xmm7
    addsd   %xmm2, %xmm7
    movsd   .Lc7(%rip), %xmm8
    mulsd   %xmm3, %xmm8
    subsd   %xmm8, %xmm7
    movsd   .Lc11(%rip), %xmm8
    mulsd   %xmm4, %xmm8
    addsd   %xmm8, %xmm7
    divsd   .Lc6(%rip), %xmm7
    movsd   .Lc01(%rip), %xmm8
    mulsd   %xmm11, %xmm8            # w1
    mulsd   %xmm8, %xmm7             # acc
    movapd  %xmm8, %xmm9             # sum
    # p2 = (-s1 + 5s2 + 2s3)/6
    movsd   .Lc5(%rip), %xmm10
    mulsd   %xmm4, %xmm10
    subsd   %xmm3, %xmm10
    addsd   %xmm5, %xmm10
    addsd   %xmm5, %xmm10
    divsd   .Lc6(%rip), %xmm10
    movsd   .Lc06(%rip), %xmm8
    mulsd   %xmm12, %xmm8            # w2
    mulsd   %xmm8, %xmm10
    addsd   %xmm10, %xmm7
    addsd   %xmm8, %xmm9
    # p3 = (2s2 + 5s3 - s4)/6
    movsd   .Lc5(%rip), %xmm10
    mulsd   %xmm5, %xmm10
    addsd   %xmm4, %xmm10
    addsd   %xmm4, %xmm10
    subsd   %xmm6, %xmm10
    divsd   .Lc6(%rip), %xmm10
    movsd   .Lc03(%rip), %xmm8
    mulsd   %xmm13, %xmm8            # w3
    mulsd   %xmm8, %xmm10
    addsd   %xmm10, %xmm7
    addsd   %xmm8, %xmm9
    divsd   %xmm9, %xmm7             # r
    mulsd   %xmm15, %xmm7
    movapd  %xmm14, %xmm8
    mulsd   %xmm4, %xmm8
    addsd   %xmm8, %xmm7             # r mixed
    movsd   %xmm7, (%r8,%r11,8)

    # ---- left face ----
    # p1 = (-s0 + 5s1 + 2s2)/6
    movsd   .Lc5(%rip), %xmm9
    mulsd   %xmm3, %xmm9
    subsd   %xmm2, %xmm9
    addsd   %xmm4, %xmm9
    addsd   %xmm4, %xmm9
    divsd   .Lc6(%rip), %xmm9
    movsd   .Lc03(%rip), %xmm8
    mulsd   %xmm11, %xmm8            # w1
    mulsd   %xmm8, %xmm9             # acc
    movapd  %xmm8, %xmm7             # sum
    # p2 = (2s1 + 5s2 - s3)/6
    movsd   .Lc5(%rip), %xmm10
    mulsd   %xmm4, %xmm10
    addsd   %xmm3, %xmm10
    addsd   %xmm3, %xmm10
    subsd   %xmm5, %xmm10
    divsd   .Lc6(%rip), %xmm10
    movsd   .Lc06(%rip), %xmm8
    mulsd   %xmm12, %xmm8
    mulsd   %xmm8, %xmm10
    addsd   %xmm10, %xmm9
    addsd   %xmm8, %xmm7
    # p3 = (11s2 - 7s3 + 2s4)/6
    movsd   .Lc11(%rip), %xmm10
    mulsd   %xmm4, %xmm10
    movsd   .Lc7(%rip), %xmm8
    mulsd   %xmm5, %xmm8
    subsd   %xmm8, %xmm10
    addsd   %xmm6, %xmm10
    addsd   %xmm6, %xmm10
    divsd   .Lc6(%rip), %xmm10
    movsd   .Lc01(%rip), %xmm8
    mulsd   %xmm13, %xmm8
    mulsd   %xmm8, %xmm10
    addsd   %xmm10, %xmm9
    addsd   %xmm8, %xmm7
    divsd   %xmm7, %xmm9             # l
    mulsd   %xmm15, %xmm9
    movapd  %xmm14, %xmm8
    mulsd   %xmm4, %xmm8
    addsd   %xmm8, %xmm9             # l mixed

    movsd   (%r8,%r11,8), %xmm7      # r
    movapd  %xmm7, %xmm8
    subsd   %xmm4, %xmm8             # r - s2
    movapd  %xmm4, %xmm10
    subsd   %xmm9, %xmm10            # s2 - l
    mulsd   %xmm10, %xmm8
    xorpd   %xmm11, %xmm11
    ucomisd %xmm11, %xmm8
    ja      .Lkeep
    movapd  %xmm4, %xmm7
    movapd  %xmm4, %xmm9
.Lkeep:
    movsd   %xmm9, (%rcx,%r11,8)
    movsd   %xmm7, (%r8,%r11,8)

    incq    %r11
    cmpq    $7, %r11
    jb      .Lvar

    # clamp density and pressure
    movsd   0(%rcx), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, 0(%rcx)
    movsd   0(%r8), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, 0(%r8)
    movsd   32(%rcx), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%rcx)
    movsd   32(%r8), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%r8)

    addq    $56, %r10
    addq    $56, %rcx
    addq    $56, %r8
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lcell
.Ldone:
    ret
    .size spark_weno, .-spark_weno

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
.Lone:      .double 1.0
.Lc3:       .double 3.0
.Lc4:       .double 4.0
.Lc5:       .double 5.0
.Lc6:       .double 6.0
.Lc7:       .double 7.0
.Lc11:      .double 11.0
.Lc13_12:   .double 1.0833333333333333
.Lquarter:  .double 0.25
.Leps:      .double 1.0e-36
.Lc01:      .double 0.1
.Lc03:      .double 0.3
.Lc06:      .double 0.6

    .section .note.GNU-stack,"",@progbits
