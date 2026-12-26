    .text
    .globl  spark_weno
    .type   spark_weno, @function
# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres, double *qm, double *qp)
# rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
# rcx = qm, r8 = qp
spark_weno:
    movsd   %xmm0, -8(%rsp)          # smalldens (red zone, no calls)
    movsd   %xmm1, -16(%rsp)         # smallpres
    xorl    %r9d, %r9d               # i = 0

.Lcell:
    movsd   (%rdx,%r9,8), %xmm13     # f
    movsd   .LC_one(%rip), %xmm12
    subsd   %xmm13, %xmm12           # 1 - f
    xorl    %r10d, %r10d             # v = 0

.Lvar:
    movsd   (%rsi,%r10,8), %xmm2     # s0
    movsd   56(%rsi,%r10,8), %xmm3   # s1
    movsd   112(%rsi,%r10,8), %xmm4  # s2
    movsd   168(%rsi,%r10,8), %xmm5  # s3
    movsd   224(%rsi,%r10,8), %xmm6  # s4

    # ---- b1 -> xmm8
    movapd  %xmm3, %xmm7
    addsd   %xmm3, %xmm7             # 2 s1
    movapd  %xmm2, %xmm8
    subsd   %xmm7, %xmm8
    addsd   %xmm4, %xmm8             # d1 = s0 - 2s1 + s2
    addsd   %xmm7, %xmm7             # 4 s1
    movapd  %xmm2, %xmm9
    subsd   %xmm7, %xmm9
    movapd  %xmm4, %xmm10
    mulsd   .LC_three(%rip), %xmm10
    addsd   %xmm10, %xmm9            # e1 = s0 - 4s1 + 3s2
    mulsd   %xmm8, %xmm8
    mulsd   .LC_1312(%rip), %xmm8
    mulsd   %xmm9, %xmm9
    mulsd   .LC_quarter(%rip), %xmm9
    addsd   %xmm9, %xmm8             # b1

    # ---- b2 -> xmm9
    movapd  %xmm4, %xmm10
    addsd   %xmm4, %xmm10            # 2 s2
    movapd  %xmm3, %xmm9
    subsd   %xmm10, %xmm9
    addsd   %xmm5, %xmm9             # d2 = s1 - 2s2 + s3
    movapd  %xmm3, %xmm11
    subsd   %xmm5, %xmm11            # e2 = s1 - s3
    mulsd   %xmm9, %xmm9
    mulsd   .LC_1312(%rip), %xmm9
    mulsd   %xmm11, %xmm11
    mulsd   .LC_quarter(%rip), %xmm11
    addsd   %xmm11, %xmm9            # b2

    # ---- b3 -> xmm10
    movapd  %xmm5, %xmm7
    addsd   %xmm5, %xmm7             # 2 s3
    movapd  %xmm4, %xmm10
    subsd   %xmm7, %xmm10
    addsd   %xmm6, %xmm10            # d3 = s2 - 2s3 + s4
    addsd   %xmm7, %xmm7             # 4 s3
    movapd  %xmm4, %xmm11
    mulsd   .LC_three(%rip), %xmm11
    subsd   %xmm7, %xmm11
    addsd   %xmm6, %xmm11            # e3 = 3s2 - 4s3 + s4
    mulsd   %xmm10, %xmm10
    mulsd   .LC_1312(%rip), %xmm10
    mulsd   %xmm11, %xmm11
    mulsd   .LC_quarter(%rip), %xmm11
    addsd   %xmm11, %xmm10           # b3

    # ---- tau = |b1 - b3| -> xmm7
    movapd  %xmm8, %xmm7
    subsd   %xmm10, %xmm7
    andpd   .LC_absmask(%rip), %xmm7

    # ---- c1 -> xmm11, c2 -> xmm0, c3 -> xmm7
    addsd   .LC_eps(%rip), %xmm8
    movapd  %xmm7, %xmm11
    divsd   %xmm8, %xmm11
    addsd   .LC_one(%rip), %xmm11    # c1
    addsd   .LC_eps(%rip), %xmm9
    movapd  %xmm7, %xmm0
    divsd   %xmm9, %xmm0
    addsd   .LC_one(%rip), %xmm0     # c2
    addsd   .LC_eps(%rip), %xmm10
    divsd   %xmm10, %xmm7
    addsd   .LC_one(%rip), %xmm7     # c3

    # ---- right weights
    movapd  %xmm11, %xmm8
    mulsd   .LC_p1(%rip), %xmm8      # w1 = 0.1 c1
    movapd  %xmm0, %xmm9
    mulsd   .LC_p6(%rip), %xmm9      # w2 = 0.6 c2
    movapd  %xmm7, %xmm10
    mulsd   .LC_p3(%rip), %xmm10     # w3 = 0.3 c3
    movapd  %xmm8, %xmm1
    addsd   %xmm9, %xmm1
    addsd   %xmm10, %xmm1            # sum

    # P1 = 2s0 - 7s1 + 11s2
    movapd  %xmm2, %xmm14
    addsd   %xmm2, %xmm14
    movapd  %xmm3, %xmm15
    mulsd   .LC_seven(%rip), %xmm15
    subsd   %xmm15, %xmm14
    movapd  %xmm4, %xmm15
    mulsd   .LC_eleven(%rip), %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm8, %xmm14
    # P2 = -s1 + 5s2 + 2s3
    movapd  %xmm4, %xmm15
    mulsd   .LC_five(%rip), %xmm15
    subsd   %xmm3, %xmm15
    movapd  %xmm5, %xmm8
    addsd   %xmm5, %xmm8
    addsd   %xmm8, %xmm15
    mulsd   %xmm9, %xmm15
    addsd   %xmm15, %xmm14
    # P3 = 2s2 + 5s3 - s4
    movapd  %xmm5, %xmm15
    mulsd   .LC_five(%rip), %xmm15
    movapd  %xmm4, %xmm8
    addsd   %xmm4, %xmm8
    addsd   %xmm8, %xmm15
    subsd   %xmm6, %xmm15
    mulsd   %xmm10, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   .LC_six(%rip), %xmm1
    divsd   %xmm1, %xmm14            # right

    # ---- left weights
    movapd  %xmm11, %xmm8
    mulsd   .LC_p3(%rip), %xmm8      # 0.3 c1
    movapd  %xmm7, %xmm10
    mulsd   .LC_p1(%rip), %xmm10     # 0.1 c3
    movapd  %xmm8, %xmm1
    addsd   %xmm9, %xmm1
    addsd   %xmm10, %xmm1            # sum

    # L1 = -s0 + 5s1 + 2s2
    movapd  %xmm3, %xmm15
    mulsd   .LC_five(%rip), %xmm15
    subsd   %xmm2, %xmm15
    movapd  %xmm4, %xmm0
    addsd   %xmm4, %xmm0
    addsd   %xmm0, %xmm15
    mulsd   %xmm8, %xmm15
    # L2 = 2s1 + 5s2 - s3
    movapd  %xmm4, %xmm0
    mulsd   .LC_five(%rip), %xmm0
    movapd  %xmm3, %xmm7
    addsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm0
    subsd   %xmm5, %xmm0
    mulsd   %xmm9, %xmm0
    addsd   %xmm0, %xmm15
    # L3 = 11s2 - 7s3 + 2s4
    movapd  %xmm4, %xmm0
    mulsd   .LC_eleven(%rip), %xmm0
    movapd  %xmm5, %xmm7
    mulsd   .LC_seven(%rip), %xmm7
    subsd   %xmm7, %xmm0
    movapd  %xmm6, %xmm7
    addsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm0
    mulsd   %xmm10, %xmm0
    addsd   %xmm0, %xmm15
    mulsd   .LC_six(%rip), %xmm1
    divsd   %xmm1, %xmm15            # left

    # ---- flattening
    movapd  %xmm4, %xmm0
    mulsd   %xmm12, %xmm0            # (1-f) s2
    mulsd   %xmm13, %xmm14
    addsd   %xmm0, %xmm14            # right
    mulsd   %xmm13, %xmm15
    addsd   %xmm0, %xmm15            # left

    # ---- monotonicity check
    movapd  %xmm14, %xmm0
    subsd   %xmm4, %xmm0             # right - s2
    movapd  %xmm4, %xmm1
    subsd   %xmm15, %xmm1            # s2 - left
    mulsd   %xmm1, %xmm0
    xorpd   %xmm7, %xmm7
    ucomisd %xmm7, %xmm0
    ja      .Lok
    movapd  %xmm4, %xmm14
    movapd  %xmm4, %xmm15
.Lok:
    movsd   %xmm15, (%rcx,%r10,8)    # qm
    movsd   %xmm14, (%r8,%r10,8)     # qp

    incq    %r10
    cmpq    $7, %r10
    jb      .Lvar

    # ---- floors
    movsd   -8(%rsp), %xmm2
    movsd   -16(%rsp), %xmm3
    movsd   (%rcx), %xmm0
    maxsd   %xmm2, %xmm0
    movsd   %xmm0, (%rcx)
    movsd   (%r8), %xmm0
    maxsd   %xmm2, %xmm0
    movsd   %xmm0, (%r8)
    movsd   32(%rcx), %xmm0
    maxsd   %xmm3, %xmm0
    movsd   %xmm0, 32(%rcx)
    movsd   32(%r8), %xmm0
    maxsd   %xmm3, %xmm0
    movsd   %xmm0, 32(%r8)

    addq    $56, %rsi
    addq    $56, %rcx
    addq    $56, %r8
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lcell

    ret
    .size   spark_weno, .-spark_weno

    .section .rodata
    .align  16
.LC_absmask:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
    .align  8
.LC_one:     .double 1.0
.LC_three:   .double 3.0
.LC_five:    .double 5.0
.LC_six:     .double 6.0
.LC_seven:   .double 7.0
.LC_eleven:  .double 11.0
.LC_quarter: .double 0.25
.LC_1312:    .double 1.0833333333333333
.LC_p1:      .double 0.1
.LC_p3:      .double 0.3
.LC_p6:      .double 0.6
.LC_eps:     .double 1.0e-36

    .section .note.GNU-stack,"",@progbits
