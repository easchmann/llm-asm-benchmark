    .text
    .globl  spark_weno
    .type   spark_weno, @function
# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres, double *qm, double *qp)
# rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
# rcx = qm, r8 = qp
spark_weno:
    testq   %rdi, %rdi
    jle     .Ldone
    leaq    112(%rsi), %rsi          # point to s2 of cell 0, var 0
    xorq    %r9, %r9                 # i = 0
.Lcell:
    movsd   (%rdx,%r9,8), %xmm15     # f = flat[i]
    movl    $7, %r10d
.Lvar:
    movsd   -112(%rsi), %xmm2        # s0
    movsd   -56(%rsi), %xmm3         # s1
    movsd   (%rsi), %xmm4            # s2
    movsd   56(%rsi), %xmm5          # s3
    movsd   112(%rsi), %xmm6         # s4

    # ---- b1 ----
    movapd  %xmm3, %xmm7
    addsd   %xmm7, %xmm7             # 2 s1
    movapd  %xmm2, %xmm8
    subsd   %xmm7, %xmm8
    addsd   %xmm4, %xmm8             # t1 = s0 - 2s1 + s2
    movapd  %xmm8, %xmm9
    subsd   %xmm7, %xmm9
    movapd  %xmm4, %xmm10
    addsd   %xmm10, %xmm10           # 2 s2
    addsd   %xmm10, %xmm9            # u1 = s0 - 4s1 + 3s2
    mulsd   %xmm8, %xmm8
    mulsd   .Lc1312(%rip), %xmm8
    mulsd   %xmm9, %xmm9
    mulsd   .Lquarter(%rip), %xmm9
    addsd   %xmm9, %xmm8             # b1

    # ---- b2 ----
    movapd  %xmm3, %xmm9
    subsd   %xmm10, %xmm9
    addsd   %xmm5, %xmm9             # t2 = s1 - 2s2 + s3
    movapd  %xmm3, %xmm11
    subsd   %xmm5, %xmm11            # u2 = s1 - s3
    mulsd   %xmm9, %xmm9
    mulsd   .Lc1312(%rip), %xmm9
    mulsd   %xmm11, %xmm11
    mulsd   .Lquarter(%rip), %xmm11
    addsd   %xmm11, %xmm9            # b2

    # ---- b3 ----
    movapd  %xmm5, %xmm7
    addsd   %xmm7, %xmm7             # 2 s3
    movapd  %xmm4, %xmm11
    subsd   %xmm7, %xmm11
    addsd   %xmm6, %xmm11            # t3 = s2 - 2s3 + s4
    movapd  %xmm11, %xmm12
    addsd   %xmm10, %xmm12
    subsd   %xmm7, %xmm12            # u3 = 3s2 - 4s3 + s4
    mulsd   %xmm11, %xmm11
    mulsd   .Lc1312(%rip), %xmm11
    mulsd   %xmm12, %xmm12
    mulsd   .Lquarter(%rip), %xmm12
    addsd   %xmm12, %xmm11           # b3

    # ---- tau ----
    movapd  %xmm8, %xmm12
    subsd   %xmm11, %xmm12
    andpd   .Labsmask(%rip), %xmm12  # tau = |b1 - b3|

    # ---- c_k ----
    movsd   .Leps(%rip), %xmm13
    addsd   %xmm13, %xmm8
    addsd   %xmm13, %xmm9
    addsd   %xmm13, %xmm11
    movapd  %xmm12, %xmm7
    divsd   %xmm8, %xmm7
    addsd   .Lone(%rip), %xmm7       # c1
    movapd  %xmm12, %xmm8
    divsd   %xmm9, %xmm8
    addsd   .Lone(%rip), %xmm8       # c2
    movapd  %xmm12, %xmm9
    divsd   %xmm11, %xmm9
    addsd   .Lone(%rip), %xmm9       # c3

    # ---- right face ----
    # p1 = (2s0 - 7s1 + 11s2)/6
    movapd  %xmm2, %xmm10
    addsd   %xmm10, %xmm10
    movapd  %xmm3, %xmm11
    mulsd   .Lseven(%rip), %xmm11
    subsd   %xmm11, %xmm10
    movapd  %xmm4, %xmm11
    mulsd   .Leleven(%rip), %xmm11
    addsd   %xmm11, %xmm10
    mulsd   .Lsixth(%rip), %xmm10
    movapd  %xmm7, %xmm11
    mulsd   .Lp1(%rip), %xmm11       # w1 = 0.1 c1
    movapd  %xmm11, %xmm13           # sum
    mulsd   %xmm11, %xmm10
    movapd  %xmm10, %xmm12           # num
    # p2 = (-s1 + 5s2 + 2s3)/6
    movapd  %xmm4, %xmm10
    mulsd   .Lfive(%rip), %xmm10
    subsd   %xmm3, %xmm10
    movapd  %xmm5, %xmm11
    addsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm10
    mulsd   .Lsixth(%rip), %xmm10
    movapd  %xmm8, %xmm11
    mulsd   .Lp6(%rip), %xmm11       # w2 = 0.6 c2
    addsd   %xmm11, %xmm13
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm12
    # p3 = (2s2 + 5s3 - s4)/6
    movapd  %xmm5, %xmm10
    mulsd   .Lfive(%rip), %xmm10
    subsd   %xmm6, %xmm10
    movapd  %xmm4, %xmm11
    addsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm10
    mulsd   .Lsixth(%rip), %xmm10
    movapd  %xmm9, %xmm11
    mulsd   .Lp3(%rip), %xmm11       # w3 = 0.3 c3
    addsd   %xmm11, %xmm13
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm12
    divsd   %xmm13, %xmm12           # right

    # ---- left face ----
    # q1 = (-s0 + 5s1 + 2s2)/6
    movapd  %xmm3, %xmm10
    mulsd   .Lfive(%rip), %xmm10
    subsd   %xmm2, %xmm10
    movapd  %xmm4, %xmm11
    addsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm10
    mulsd   .Lsixth(%rip), %xmm10
    movapd  %xmm7, %xmm11
    mulsd   .Lp3(%rip), %xmm11       # 0.3 c1
    movapd  %xmm11, %xmm13
    mulsd   %xmm11, %xmm10
    movapd  %xmm10, %xmm14
    # q2 = (2s1 + 5s2 - s3)/6
    movapd  %xmm4, %xmm10
    mulsd   .Lfive(%rip), %xmm10
    subsd   %xmm5, %xmm10
    movapd  %xmm3, %xmm11
    addsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm10
    mulsd   .Lsixth(%rip), %xmm10
    movapd  %xmm8, %xmm11
    mulsd   .Lp6(%rip), %xmm11       # 0.6 c2
    addsd   %xmm11, %xmm13
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm14
    # q3 = (11s2 - 7s3 + 2s4)/6
    movapd  %xmm4, %xmm10
    mulsd   .Leleven(%rip), %xmm10
    movapd  %xmm5, %xmm11
    mulsd   .Lseven(%rip), %xmm11
    subsd   %xmm11, %xmm10
    movapd  %xmm6, %xmm11
    addsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm10
    mulsd   .Lsixth(%rip), %xmm10
    movapd  %xmm9, %xmm11
    mulsd   .Lp1(%rip), %xmm11       # 0.1 c3
    addsd   %xmm11, %xmm13
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm14
    divsd   %xmm13, %xmm14           # left

    # ---- flattening ----
    movsd   .Lone(%rip), %xmm10
    subsd   %xmm15, %xmm10
    mulsd   %xmm4, %xmm10            # (1-f)*s2
    mulsd   %xmm15, %xmm12
    addsd   %xmm10, %xmm12           # right
    mulsd   %xmm15, %xmm14
    addsd   %xmm10, %xmm14           # left

    # ---- monotonicity check ----
    movapd  %xmm12, %xmm10
    subsd   %xmm4, %xmm10
    movapd  %xmm4, %xmm11
    subsd   %xmm14, %xmm11
    mulsd   %xmm11, %xmm10
    xorpd   %xmm13, %xmm13
    ucomisd %xmm13, %xmm10
    ja      .Lstore
    movapd  %xmm4, %xmm12
    movapd  %xmm4, %xmm14
.Lstore:
    movsd   %xmm14, (%rcx)
    movsd   %xmm12, (%r8)

    addq    $8, %rsi
    addq    $8, %rcx
    addq    $8, %r8
    decl    %r10d
    jnz     .Lvar

    # ---- floors on density and pressure ----
    movsd   -56(%rcx), %xmm10
    maxsd   %xmm0, %xmm10
    movsd   %xmm10, -56(%rcx)
    movsd   -24(%rcx), %xmm10
    maxsd   %xmm1, %xmm10
    movsd   %xmm10, -24(%rcx)
    movsd   -56(%r8), %xmm10
    maxsd   %xmm0, %xmm10
    movsd   %xmm10, -56(%r8)
    movsd   -24(%r8), %xmm10
    maxsd   %xmm1, %xmm10
    movsd   %xmm10, -24(%r8)

    incq    %r9
    cmpq    %rdi, %r9
    jl      .Lcell
.Ldone:
    ret
    .size   spark_weno, .-spark_weno

    .section .rodata
    .p2align 4
.Labsmask:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Lc1312:
    .double 1.0833333333333333       # 13/12
.Lquarter:
    .double 0.25
.Leps:
    .double 1.0e-36
.Lone:
    .double 1.0
.Lseven:
    .double 7.0
.Leleven:
    .double 11.0
.Lfive:
    .double 5.0
.Lsixth:
    .double 0.16666666666666666
.Lp1:
    .double 0.1
.Lp3:
    .double 0.3
.Lp6:
    .double 0.6

    .section .note.GNU-stack,"",@progbits
