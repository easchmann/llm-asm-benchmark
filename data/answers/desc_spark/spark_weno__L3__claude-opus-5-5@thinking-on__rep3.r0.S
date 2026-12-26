# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres, double *qm, double *qp)
# rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
# rcx = qm, r8 = qp

        .section .rodata
        .align 16
.Labsmask:
        .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lc1312:   .double 1.0833333333333333        # 13/12
.Lquarter: .double 0.25
.Lthree:   .double 3.0
.Leps:     .double 1.0e-36
.Lone:     .double 1.0
.Lp1:      .double 0.1
.Lp6:      .double 0.6
.Lp3:      .double 0.3
.Lsixth:   .double 0.16666666666666666
.Lseven:   .double 7.0
.Leleven:  .double 11.0
.Lfive:    .double 5.0

        .text
        .globl spark_weno
        .type spark_weno, @function
spark_weno:
        testq   %rdi, %rdi
        jle     .Ldone

.Lcell:
        xorq    %r10, %r10                    # v = 0
.Lvar:
        vmovsd  (%rsi,%r10,8), %xmm2          # s0
        vmovsd  56(%rsi,%r10,8), %xmm3        # s1
        vmovsd  112(%rsi,%r10,8), %xmm4       # s2
        vmovsd  168(%rsi,%r10,8), %xmm5       # s3
        vmovsd  224(%rsi,%r10,8), %xmm6       # s4

        # ---- b1 ----
        vaddsd  %xmm3, %xmm3, %xmm7           # 2 s1
        vsubsd  %xmm7, %xmm2, %xmm8           # s0 - 2 s1
        vaddsd  %xmm4, %xmm8, %xmm8           # d1
        vaddsd  %xmm7, %xmm7, %xmm9           # 4 s1
        vsubsd  %xmm9, %xmm2, %xmm10          # s0 - 4 s1
        vmulsd  .Lthree(%rip), %xmm4, %xmm11  # 3 s2
        vaddsd  %xmm11, %xmm10, %xmm10        # e1
        vmulsd  %xmm8, %xmm8, %xmm8
        vmulsd  .Lc1312(%rip), %xmm8, %xmm8
        vmulsd  %xmm10, %xmm10, %xmm10
        vmulsd  .Lquarter(%rip), %xmm10, %xmm10
        vaddsd  %xmm10, %xmm8, %xmm12         # b1

        # ---- b2 ----
        vaddsd  %xmm4, %xmm4, %xmm7           # 2 s2
        vsubsd  %xmm7, %xmm3, %xmm8
        vaddsd  %xmm5, %xmm8, %xmm8           # d2
        vsubsd  %xmm5, %xmm3, %xmm9           # e2
        vmulsd  %xmm8, %xmm8, %xmm8
        vmulsd  .Lc1312(%rip), %xmm8, %xmm8
        vmulsd  %xmm9, %xmm9, %xmm9
        vmulsd  .Lquarter(%rip), %xmm9, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm13          # b2

        # ---- b3 ----
        vaddsd  %xmm5, %xmm5, %xmm7           # 2 s3
        vsubsd  %xmm7, %xmm4, %xmm8
        vaddsd  %xmm6, %xmm8, %xmm8           # d3
        vaddsd  %xmm7, %xmm7, %xmm9           # 4 s3
        vsubsd  %xmm9, %xmm11, %xmm10         # 3 s2 - 4 s3
        vaddsd  %xmm6, %xmm10, %xmm10         # e3
        vmulsd  %xmm8, %xmm8, %xmm8
        vmulsd  .Lc1312(%rip), %xmm8, %xmm8
        vmulsd  %xmm10, %xmm10, %xmm10
        vmulsd  .Lquarter(%rip), %xmm10, %xmm10
        vaddsd  %xmm10, %xmm8, %xmm14         # b3

        # ---- tau, c_k ----
        vsubsd  %xmm14, %xmm12, %xmm15
        vandpd  .Labsmask(%rip), %xmm15, %xmm15   # tau
        vmovsd  .Leps(%rip), %xmm7
        vmovsd  .Lone(%rip), %xmm8
        vaddsd  %xmm7, %xmm12, %xmm12
        vdivsd  %xmm12, %xmm15, %xmm12
        vaddsd  %xmm8, %xmm12, %xmm12         # c1
        vaddsd  %xmm7, %xmm13, %xmm13
        vdivsd  %xmm13, %xmm15, %xmm13
        vaddsd  %xmm8, %xmm13, %xmm13         # c2
        vaddsd  %xmm7, %xmm14, %xmm14
        vdivsd  %xmm14, %xmm15, %xmm14
        vaddsd  %xmm8, %xmm14, %xmm14         # c3

        # ---- right face ----
        vaddsd  %xmm2, %xmm2, %xmm7           # 2 s0
        vmulsd  .Lseven(%rip), %xmm3, %xmm8
        vsubsd  %xmm8, %xmm7, %xmm7
        vmulsd  .Leleven(%rip), %xmm4, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7
        vmulsd  .Lsixth(%rip), %xmm7, %xmm7   # p1
        vmulsd  .Lp1(%rip), %xmm12, %xmm8     # w1
        vmulsd  %xmm8, %xmm7, %xmm7           # num
        vmovapd %xmm8, %xmm9                  # sum

        vmulsd  .Lfive(%rip), %xmm4, %xmm10
        vsubsd  %xmm3, %xmm10, %xmm10
        vaddsd  %xmm5, %xmm5, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vmulsd  .Lsixth(%rip), %xmm10, %xmm10 # p2
        vmulsd  .Lp6(%rip), %xmm13, %xmm11    # w2
        vmulsd  %xmm11, %xmm10, %xmm10
        vaddsd  %xmm10, %xmm7, %xmm7
        vaddsd  %xmm11, %xmm9, %xmm9

        vaddsd  %xmm4, %xmm4, %xmm10
        vmulsd  .Lfive(%rip), %xmm5, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vsubsd  %xmm6, %xmm10, %xmm10
        vmulsd  .Lsixth(%rip), %xmm10, %xmm10 # p3
        vmulsd  .Lp3(%rip), %xmm14, %xmm11    # w3
        vmulsd  %xmm11, %xmm10, %xmm10
        vaddsd  %xmm10, %xmm7, %xmm7
        vaddsd  %xmm11, %xmm9, %xmm9
        vdivsd  %xmm9, %xmm7, %xmm7           # right

        # ---- left face ----
        vmulsd  .Lfive(%rip), %xmm3, %xmm8
        vsubsd  %xmm2, %xmm8, %xmm8
        vaddsd  %xmm4, %xmm4, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8
        vmulsd  .Lsixth(%rip), %xmm8, %xmm8   # m1
        vmulsd  .Lp3(%rip), %xmm12, %xmm9     # 0.3 c1
        vmulsd  %xmm9, %xmm8, %xmm8
        vmovapd %xmm9, %xmm15

        vmulsd  .Lfive(%rip), %xmm4, %xmm10
        vaddsd  %xmm3, %xmm3, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vsubsd  %xmm5, %xmm10, %xmm10
        vmulsd  .Lsixth(%rip), %xmm10, %xmm10 # m2
        vmulsd  .Lp6(%rip), %xmm13, %xmm11
        vmulsd  %xmm11, %xmm10, %xmm10
        vaddsd  %xmm10, %xmm8, %xmm8
        vaddsd  %xmm11, %xmm15, %xmm15

        vmulsd  .Leleven(%rip), %xmm4, %xmm10
        vmulsd  .Lseven(%rip), %xmm5, %xmm11
        vsubsd  %xmm11, %xmm10, %xmm10
        vaddsd  %xmm6, %xmm6, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vmulsd  .Lsixth(%rip), %xmm10, %xmm10 # m3
        vmulsd  .Lp1(%rip), %xmm14, %xmm11
        vmulsd  %xmm11, %xmm10, %xmm10
        vaddsd  %xmm10, %xmm8, %xmm8
        vaddsd  %xmm11, %xmm15, %xmm15
        vdivsd  %xmm15, %xmm8, %xmm8          # left

        # ---- flattening ----
        vmovsd  (%rdx), %xmm9                 # f
        vmovsd  .Lone(%rip), %xmm10
        vsubsd  %xmm9, %xmm10, %xmm10         # 1 - f
        vmulsd  %xmm4, %xmm10, %xmm11         # (1-f) s2
        vmulsd  %xmm9, %xmm7, %xmm7
        vaddsd  %xmm11, %xmm7, %xmm7          # right
        vmulsd  %xmm9, %xmm8, %xmm8
        vaddsd  %xmm11, %xmm8, %xmm8          # left

        # ---- monotonicity check ----
        vsubsd  %xmm4, %xmm7, %xmm11          # right - s2
        vsubsd  %xmm8, %xmm4, %xmm12          # s2 - left
        vmulsd  %xmm12, %xmm11, %xmm11
        vxorpd  %xmm13, %xmm13, %xmm13
        vucomisd %xmm11, %xmm13               # 0 >= prod ?
        jb      .Lstore
        vmovapd %xmm4, %xmm7
        vmovapd %xmm4, %xmm8
.Lstore:
        vmovsd  %xmm8, (%rcx,%r10,8)          # qm
        vmovsd  %xmm7, (%r8,%r10,8)           # qp

        incq    %r10
        cmpq    $7, %r10
        jne     .Lvar

        # ---- floors ----
        vmovsd  (%rcx), %xmm2
        vmaxsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rcx)
        vmovsd  (%r8), %xmm2
        vmaxsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r8)
        vmovsd  32(%rcx), %xmm2
        vmaxsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 32(%rcx)
        vmovsd  32(%r8), %xmm2
        vmaxsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 32(%r8)

        addq    $56, %rsi
        addq    $56, %rcx
        addq    $56, %r8
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lcell

.Ldone:
        vzeroupper
        ret
        .size spark_weno, .-spark_weno

        .section .note.GNU-stack,"",@progbits
