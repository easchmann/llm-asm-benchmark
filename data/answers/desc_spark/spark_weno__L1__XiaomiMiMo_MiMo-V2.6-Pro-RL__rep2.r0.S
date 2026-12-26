# ---------------------------------------------------------------------------
# spark_weno
#
#   void spark_weno(long n, const double *q, const double *flat,
#                   double smalldens, double smallpres,
#                   double *qm, double *qp);
#
# System V amd64 calling convention:
#   rdi = n, rsi = q, rdx = flat, rcx = qm, r8 = qp
#   xmm0 = smalldens, xmm1 = smallpres
#
# Cell i stores 7 consecutive doubles at q[7*(i+2) .. 7*(i+2)+6].
# Hence the base of the stencil of cell i (cells i-2 .. i+2) sits at
# byte offset 56*i from q, and the displacement D = 56*i + 8*v is the
# same for q (stencil element i-2), qm and qp.
#
# Register map inside the variable loop:
#   xmm0..xmm4      s0..s4
#   xmm13           f = flat[i]
#   xmm5..xmm7      b1,b2,b3  ->  w1r,w2r,w3r
#   xmm8            tau -> c3 -> w3l
#   xmm9,xmm12      w1l, w2l
#   xmm10,xmm11     temporaries
#   xmm14,xmm15     r, l accumulators
#   r9 = i, r10 = v, r11 = D, rax = 56*i
# ---------------------------------------------------------------------------

        .text
        .p2align 4

        .globl  spark_weno
        .type   spark_weno, @function
spark_weno:
        subq    $16, %rsp
        movsd   %xmm0, (%rsp)               # smalldens
        movsd   %xmm1, 8(%rsp)              # smallpres

        xorq    %r9, %r9                    # i = 0
        cmpq    %rdi, %r9
        jae     .Ldone

.Lcell:
        movsd   (%rdx,%r9,8), %xmm13        # f = flat[i]
        imulq   $56, %r9, %rax              # D0 = 56*i
        movq    %rax, %r11                  # D = D0 + 8*v
        xorq    %r10, %r10                  # v = 0

.Lvar:
        # ---- stencil s0..s4 ---------------------------------------------
        movsd   (%rsi,%r11), %xmm0          # s0
        movsd   56(%rsi,%r11), %xmm1        # s1
        movsd   112(%rsi,%r11), %xmm2       # s2
        movsd   168(%rsi,%r11), %xmm3       # s3
        movsd   224(%rsi,%r11), %xmm4       # s4

        # ---- b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 --------------
        movsd   %xmm1, %xmm5
        addsd   %xmm5, %xmm5                # 2*s1
        movsd   %xmm0, %xmm10
        subsd   %xmm5, %xmm10
        addsd   %xmm2, %xmm10               # s0-2*s1+s2
        mulsd   %xmm10, %xmm10
        mulsd   .Lc13_12(%rip), %xmm10

        movsd   %xmm1, %xmm5
        mulsd   .Lc4(%rip), %xmm5           # 4*s1
        movsd   %xmm2, %xmm11
        mulsd   .Lc3(%rip), %xmm11          # 3*s2
        subsd   %xmm5, %xmm11
        addsd   %xmm0, %xmm11               # s0-4*s1+3*s2
        mulsd   %xmm11, %xmm11
        mulsd   .Lc1_4(%rip), %xmm11
        addsd   %xmm11, %xmm10
        movapd  %xmm10, %xmm5               # b1

        # ---- b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 -------------------
        movsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm6                # 2*s2
        movsd   %xmm1, %xmm10
        subsd   %xmm6, %xmm10
        addsd   %xmm3, %xmm10               # s1-2*s2+s3
        mulsd   %xmm10, %xmm10
        mulsd   .Lc13_12(%rip), %xmm10

        movsd   %xmm1, %xmm11
        subsd   %xmm3, %xmm11               # s1-s3
        mulsd   %xmm11, %xmm11
        mulsd   .Lc1_4(%rip), %xmm11
        addsd   %xmm11, %xmm10
        movapd  %xmm10, %xmm6               # b2

        # ---- b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 --------------
        movsd   %xmm3, %xmm7
        addsd   %xmm7, %xmm7                # 2*s3
        movsd   %xmm2, %xmm10
        subsd   %xmm7, %xmm10
        addsd   %xmm4, %xmm10               # s2-2*s3+s4
        mulsd   %xmm10, %xmm10
        mulsd   .Lc13_12(%rip), %xmm10

        movsd   %xmm2, %xmm11
        mulsd   .Lc3(%rip), %xmm11          # 3*s2
        movsd   %xmm3, %xmm15
        mulsd   .Lc4(%rip), %xmm15          # 4*s3
        subsd   %xmm15, %xmm11
        addsd   %xmm4, %xmm11               # 3*s2-4*s3+s4
        mulsd   %xmm11, %xmm11
        mulsd   .Lc1_4(%rip), %xmm11
        addsd   %xmm11, %xmm10
        movapd  %xmm10, %xmm7               # b3

        # ---- tau = |b1 - b3| (b's are >= 0) -----------------------------
        movsd   %xmm5, %xmm8
        maxsd   %xmm7, %xmm8                # max(b1,b3)
        movsd   %xmm5, %xmm10
        minsd   %xmm7, %xmm10               # min(b1,b3)
        subsd   %xmm10, %xmm8               # tau

        # ---- c_k = 1 + tau/(b_k + 1e-36) -------------------------------
        movsd   %xmm5, %xmm15
        addsd   .Leps(%rip), %xmm15
        movsd   %xmm8, %xmm10
        divsd   %xmm15, %xmm10
        addsd   .Lone(%rip), %xmm10         # c1

        movsd   %xmm6, %xmm15
        addsd   .Leps(%rip), %xmm15
        movsd   %xmm8, %xmm11
        divsd   %xmm15, %xmm11
        addsd   .Lone(%rip), %xmm11         # c2

        movsd   %xmm7, %xmm15
        addsd   .Leps(%rip), %xmm15
        divsd   %xmm15, %xmm8
        addsd   .Lone(%rip), %xmm8          # c3

        # ---- right face weights: d = (0.1, 0.6, 0.3) --------------------
        movsd   %xmm10, %xmm5
        mulsd   .LdR1(%rip), %xmm5          # 0.1*c1
        movsd   %xmm11, %xmm6
        mulsd   .LdR2(%rip), %xmm6          # 0.6*c2
        movsd   %xmm8, %xmm7
        mulsd   .LdR3(%rip), %xmm7          # 0.3*c3
        movsd   %xmm5, %xmm15
        addsd   %xmm6, %xmm15
        addsd   %xmm7, %xmm15               # a1+a2+a3
        divsd   %xmm15, %xmm5               # w1r
        divsd   %xmm15, %xmm6               # w2r
        divsd   %xmm15, %xmm7               # w3r

        # ---- left face weights: d = (0.3, 0.6, 0.1) ---------------------
        movsd   %xmm10, %xmm9
        mulsd   .LdL1(%rip), %xmm9          # 0.3*c1
        movsd   %xmm11, %xmm12
        mulsd   .LdL2(%rip), %xmm12         # 0.6*c2
        mulsd   .LdL3(%rip), %xmm8          # 0.1*c3
        movsd   %xmm9, %xmm10
        addsd   %xmm12, %xmm10
        addsd   %xmm8, %xmm10               # a1+a2+a3
        divsd   %xmm10, %xmm9               # w1l
        divsd   %xmm10, %xmm12              # w2l
        divsd   %xmm10, %xmm8               # w3l

        # ---- right term 1: w1r*(2*s0-7*s1+11*s2)/6 ----------------------
        movsd   %xmm0, %xmm10
        addsd   %xmm10, %xmm10              # 2*s0
        movsd   %xmm1, %xmm11
        mulsd   .Lc7(%rip), %xmm11
        subsd   %xmm11, %xmm10              # 2*s0 - 7*s1
        movsd   %xmm2, %xmm11
        mulsd   .Lc11(%rip), %xmm11
        addsd   %xmm11, %xmm10
        mulsd   .Lc1_6(%rip), %xmm10
        mulsd   %xmm5, %xmm10
        movapd  %xmm10, %xmm14              # r

        # ---- left term 1: w1l*(-s0+5*s1+2*s2)/6 -------------------------
        movsd   %xmm1, %xmm10
        mulsd   .Lc5(%rip), %xmm10
        subsd   %xmm0, %xmm10               # -s0 + 5*s1
        movsd   %xmm2, %xmm11
        addsd   %xmm11, %xmm11              # 2*s2
        addsd   %xmm11, %xmm10
        mulsd   .Lc1_6(%rip), %xmm10
        mulsd   %xmm9, %xmm10
        movapd  %xmm10, %xmm15              # l

        # ---- right term 2: w2r*(-s1+5*s2+2*s3)/6 ------------------------
        movsd   %xmm2, %xmm10
        mulsd   .Lc5(%rip), %xmm10
        subsd   %xmm1, %xmm10               # -s1 + 5*s2
        movsd   %xmm3, %xmm11
        addsd   %xmm11, %xmm11              # 2*s3
        addsd   %xmm11, %xmm10
        mulsd   .Lc1_6(%rip), %xmm10
        mulsd   %xmm6, %xmm10
        addsd   %xmm10, %xmm14

        # ---- left term 2: w2l*(2*s1+5*s2-s3)/6 --------------------------
        movsd   %xmm1, %xmm10
        addsd   %xmm10, %xmm10              # 2*s1
        movsd   %xmm2, %xmm11
        mulsd   .Lc5(%rip), %xmm11          # 5*s2
        addsd   %xmm11, %xmm10
        subsd   %xmm3, %xmm10
        mulsd   .Lc1_6(%rip), %xmm10
        mulsd   %xmm12, %xmm10
        addsd   %xmm10, %xmm15

        # ---- right term 3: w3r*(2*s2+5*s3-s4)/6 -------------------------
        movsd   %xmm2, %xmm10
        addsd   %xmm10, %xmm10              # 2*s2
        movsd   %xmm3, %xmm11
        mulsd   .Lc5(%rip), %xmm11          # 5*s3
        addsd   %xmm11, %xmm10
        subsd   %xmm4, %xmm10
        mulsd   .Lc1_6(%rip), %xmm10
        mulsd   %xmm7, %xmm10
        addsd   %xmm10, %xmm14

        # ---- left term 3: w3l*(11*s2-7*s3+2*s4)/6 -----------------------
        movsd   %xmm2, %xmm10
        mulsd   .Lc11(%rip), %xmm10
        movsd   %xmm3, %xmm11
        mulsd   .Lc7(%rip), %xmm11
        subsd   %xmm11, %xmm10              # 11*s2 - 7*s3
        movsd   %xmm4, %xmm11
        addsd   %xmm11, %xmm11              # 2*s4
        addsd   %xmm11, %xmm10
        mulsd   .Lc1_6(%rip), %xmm10
        mulsd   %xmm8, %xmm10
        addsd   %xmm10, %xmm15

        # ---- blend with flatness:  x = f*x + (1-f)*s2 --------------------
        movsd   .Lone(%rip), %xmm10
        subsd   %xmm13, %xmm10              # 1 - f
        mulsd   %xmm2, %xmm10               # (1-f)*s2
        mulsd   %xmm13, %xmm14              # f*r
        addsd   %xmm14, %xmm10              # r

        movsd   .Lone(%rip), %xmm11
        subsd   %xmm13, %xmm11
        mulsd   %xmm2, %xmm11
        mulsd   %xmm13, %xmm15              # f*l
        addsd   %xmm15, %xmm11              # l

        # ---- limiter: (r-s2)*(s2-l) <= 0  =>  r = l = s2 ----------------
        movsd   %xmm10, %xmm14
        subsd   %xmm2, %xmm14               # r - s2
        movsd   %xmm2, %xmm15
        subsd   %xmm11, %xmm15              # s2 - l
        mulsd   %xmm15, %xmm14              # product
        xorpd   %xmm15, %xmm15
        ucomisd %xmm15, %xmm14
        ja      .Lstore
        movsd   %xmm2, %xmm10
        movsd   %xmm2, %xmm11

.Lstore:
        movsd   %xmm10, (%r8,%r11)          # qp[] = r
        movsd   %xmm11, (%rcx,%r11)         # qm[] = l

        addq    $8, %r11
        addq    $1, %r10
        cmpq    $7, %r10
        jb      .Lvar

        # ---- floors: density >= smalldens, pressure >= smallpres --------
        movsd   (%rsp), %xmm0               # smalldens
        movsd   (%rcx,%rax), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, (%rcx,%rax)          # qm density
        movsd   (%r8,%rax), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, (%r8,%rax)           # qp density

        movsd   8(%rsp), %xmm0              # smallpres
        movsd   32(%rcx,%rax), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 32(%rcx,%rax)        # qm pressure
        movsd   32(%r8,%rax), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 32(%r8,%rax)         # qp pressure

        addq    $1, %r9
        cmpq    %rdi, %r9
        jb      .Lcell

.Ldone:
        addq    $16, %rsp
        ret

        .size   spark_weno, .-spark_weno

        .section .rodata
        .p2align 3
.Lc13_12: .double 1.08333333333333333333
.Lc1_4:  .double 0.25
.Lc1_6:  .double 0.1666666666666666666667
.Lone:   .double 1.0
.Leps:   .double 1.0e-36
.Lc3:    .double 3.0
.Lc4:    .double 4.0
.Lc5:    .double 5.0
.Lc7:    .double 7.0
.Lc11:   .double 11.0
.LdR1:   .double 0.1
.LdR2:   .double 0.6
.LdR3:   .double 0.3
.LdL1:   .double 0.3
.LdL2:   .double 0.6
.LdL3:   .double 0.1
