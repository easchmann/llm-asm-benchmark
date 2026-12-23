# ---------------------------------------------------------------------------
# spark_weno - WENO-Z reconstruction with flattening, scalar double version.
#
# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres,
#                 double *qm, double *qp)
#
# System V AMD64:  %rdi=n  %rsi=q  %rdx=flat  %xmm0=smalldens
#                  %xmm1=smallpres  %rcx=qm  %r8=qp
# ---------------------------------------------------------------------------
        .text
        .globl  spark_weno
        .type   spark_weno, @function

        .section .rodata
        .align  8
.Lc1312:        .double 1.0833333333333333      # 13/12
.Lquarter:      .double 0.25
.Lsixth:        .double 0.16666666666666666     # 1/6
.Lone:          .double 1.0
.Ltenth:        .double 0.1
.Lsixtenths:    .double 0.6
.Lthreetenths:  .double 0.3
.Leps:          .double 1e-36
        .align  16
.LabsM:         .quad 0x7fffffffffffffff        # abs() mask for double
                .quad 0

        .text
spark_weno:
        sub     $48, %rsp
        movsd   %xmm0, (%rsp)           # [rsp+0]  = smalldens
        movsd   %xmm1, 8(%rsp)          # [rsp+8]  = smallpres
        # 16(%rsp)               = spilled blended r value
        mov     %rdi, %r9               # r9 = cell counter
        test    %r9, %r9
        je      .Ldone

.Lcell:
        xor     %r10d, %r10d            # r10 = 8*v : byte offset of variable v
        movsd   (%rdx), %xmm5           # xmm5 = f = flat[i]

.Lvloop:
        # ---- s0..s4 = variable v of cells i-2 .. i+2 ----
        movsd   (%rsi,%r10), %xmm0
        movsd   56(%rsi,%r10), %xmm1
        movsd   112(%rsi,%r10), %xmm2
        movsd   168(%rsi,%r10), %xmm3
        movsd   224(%rsi,%r10), %xmm4

        # ---- b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 ----
        movapd  %xmm1, %xmm6
        addsd   %xmm6, %xmm6            # 2*s1
        movapd  %xmm0, %xmm7
        subsd   %xmm6, %xmm7            # s0 - 2*s1
        addsd   %xmm2, %xmm7            # t0
        movapd  %xmm6, %xmm8
        addsd   %xmm8, %xmm8            # 4*s1
        movapd  %xmm2, %xmm9
        addsd   %xmm9, %xmm9            # 2*s2
        addsd   %xmm2, %xmm9            # 3*s2
        movapd  %xmm0, %xmm11
        subsd   %xmm8, %xmm11           # s0 - 4*s1
        addsd   %xmm9, %xmm11           # t1
        mulsd   %xmm7, %xmm7
        mulsd   %xmm11, %xmm11
        mulsd   .Lc1312(%rip), %xmm7
        mulsd   .Lquarter(%rip), %xmm11
        addsd   %xmm11, %xmm7           # b1   (%xmm7)

        # ---- b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 ----
        movapd  %xmm2, %xmm6
        addsd   %xmm6, %xmm6            # 2*s2
        movapd  %xmm1, %xmm8
        subsd   %xmm6, %xmm8            # s1 - 2*s2
        addsd   %xmm3, %xmm8            # t2
        movapd  %xmm1, %xmm9
        subsd   %xmm3, %xmm9            # t3 = s1 - s3
        mulsd   %xmm8, %xmm8
        mulsd   %xmm9, %xmm9
        mulsd   .Lc1312(%rip), %xmm8
        mulsd   .Lquarter(%rip), %xmm9
        addsd   %xmm9, %xmm8            # b2   (%xmm8)

        # ---- b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 ----
        movapd  %xmm3, %xmm6
        addsd   %xmm6, %xmm6            # 2*s3
        movapd  %xmm2, %xmm9
        subsd   %xmm6, %xmm9            # s2 - 2*s3
        addsd   %xmm4, %xmm9            # t4
        movapd  %xmm2, %xmm6
        addsd   %xmm6, %xmm6            # 2*s2
        addsd   %xmm2, %xmm6            # 3*s2
        movapd  %xmm3, %xmm10
        addsd   %xmm10, %xmm10          # 2*s3
        addsd   %xmm10, %xmm10          # 4*s3
        movapd  %xmm6, %xmm11
        subsd   %xmm10, %xmm11          # 3*s2 - 4*s3
        addsd   %xmm4, %xmm11           # t5
        mulsd   %xmm9, %xmm9
        mulsd   %xmm11, %xmm11
        mulsd   .Lc1312(%rip), %xmm9
        mulsd   .Lquarter(%rip), %xmm11
        addsd   %xmm11, %xmm9           # b3   (%xmm9)

        # ---- tau = |b1 - b3| ----
        movapd  %xmm7, %xmm10
        subsd   %xmm9, %xmm10
        movapd  .LabsM(%rip), %xmm6
        andpd   %xmm6, %xmm10           # tau  (%xmm10)

        # ---- ck = 1 + tau/(bk + 1e-36) ----
        movapd  %xmm7, %xmm11           # b1
        addsd   .Leps(%rip), %xmm11
        movapd  %xmm10, %xmm12
        divsd   %xmm11, %xmm12
        addsd   .Lone(%rip), %xmm12     # c1 (%xmm12)
        movapd  %xmm8, %xmm11           # b2
        addsd   .Leps(%rip), %xmm11
        movapd  %xmm10, %xmm13
        divsd   %xmm11, %xmm13
        addsd   .Lone(%rip), %xmm13     # c2 (%xmm13)
        movapd  %xmm9, %xmm11           # b3
        addsd   .Leps(%rip), %xmm11
        movapd  %xmm10, %xmm14
        divsd   %xmm11, %xmm14
        addsd   .Lone(%rip), %xmm14     # c3 (%xmm14)

        # ================= right face : d = (0.1, 0.6, 0.3) ================
        movapd  %xmm12, %xmm6
        mulsd   .Ltenth(%rip), %xmm6            # 0.1*c1
        movapd  %xmm13, %xmm7
        mulsd   .Lsixtenths(%rip), %xmm7        # 0.6*c2
        movapd  %xmm14, %xmm15
        mulsd   .Lthreetenths(%rip), %xmm15     # 0.3*c3
        movapd  %xmm6, %xmm11
        addsd   %xmm7, %xmm11
        addsd   %xmm15, %xmm11                  # sum
        divsd   %xmm11, %xmm6                   # w1
        divsd   %xmm11, %xmm7                   # w2
        divsd   %xmm11, %xmm15                  # w3

        # r = w1*(2s0-7s1+11s2)/6 + w2*(-s1+5s2+2s3)/6 + w3*(2s2+5s3-s4)/6
        movapd  %xmm1, %xmm11
        addsd   %xmm11, %xmm11          # 2*s1
        movapd  %xmm11, %xmm8
        addsd   %xmm8, %xmm8            # 4*s1
        addsd   %xmm8, %xmm11           # 6*s1
        addsd   %xmm1, %xmm11           # 7*s1
        movapd  %xmm0, %xmm9
        addsd   %xmm9, %xmm9            # 2*s0
        subsd   %xmm11, %xmm9           # 2*s0 - 7*s1
        movapd  %xmm2, %xmm8
        addsd   %xmm8, %xmm8            # 2*s2
        movapd  %xmm8, %xmm11
        addsd   %xmm11, %xmm11          # 4*s2
        addsd   %xmm11, %xmm11          # 8*s2
        addsd   %xmm8, %xmm11           # 10*s2
        addsd   %xmm2, %xmm11           # 11*s2
        addsd   %xmm11, %xmm9
        mulsd   .Lsixth(%rip), %xmm9    # u1
        movapd  %xmm6, %xmm10           # r = w1
        mulsd   %xmm9, %xmm10           #     * u1

        movapd  %xmm2, %xmm8
        addsd   %xmm8, %xmm8            # 2*s2
        addsd   %xmm8, %xmm8            # 4*s2
        addsd   %xmm2, %xmm8            # 5*s2
        movapd  %xmm3, %xmm9
        addsd   %xmm9, %xmm9            # 2*s3
        addsd   %xmm9, %xmm8            # 5*s2 + 2*s3
        subsd   %xmm1, %xmm8
        mulsd   .Lsixth(%rip), %xmm8    # u2
        mulsd   %xmm7, %xmm8            # w2 * u2
        addsd   %xmm8, %xmm10

        movapd  %xmm3, %xmm9
        addsd   %xmm9, %xmm9            # 2*s3
        movapd  %xmm9, %xmm11
        addsd   %xmm11, %xmm11          # 4*s3
        addsd   %xmm3, %xmm11           # 5*s3
        movapd  %xmm2, %xmm8
        addsd   %xmm8, %xmm8            # 2*s2
        addsd   %xmm8, %xmm11           # 5*s3 + 2*s2
        subsd   %xmm4, %xmm11
        mulsd   .Lsixth(%rip), %xmm11   # u3
        mulsd   %xmm15, %xmm11          # w3 * u3
        addsd   %xmm11, %xmm10          # r  (pre-blend)

        # r = s2 + f*(r - s2)
        subsd   %xmm2, %xmm10
        mulsd   %xmm5, %xmm10
        addsd   %xmm2, %xmm10
        movsd   %xmm10, 16(%rsp)        # spill blended r

        # ================= left face : d = (0.3, 0.6, 0.1) =================
        movapd  %xmm12, %xmm6
        mulsd   .Lthreetenths(%rip), %xmm6      # 0.3*c1
        movapd  %xmm13, %xmm7
        mulsd   .Lsixtenths(%rip), %xmm7        # 0.6*c2
        movapd  %xmm14, %xmm8
        mulsd   .Ltenth(%rip), %xmm8            # 0.1*c3
        movapd  %xmm6, %xmm9
        addsd   %xmm7, %xmm9
        addsd   %xmm8, %xmm9                    # sum
        divsd   %xmm9, %xmm6                    # w1
        divsd   %xmm9, %xmm7                    # w2
        divsd   %xmm9, %xmm8                    # w3

        # l = w1*(-s0+5s1+2s2)/6 + w2*(2s1+5s2-s3)/6 + w3*(11s2-7s3+2s4)/6
        movapd  %xmm1, %xmm9
        addsd   %xmm9, %xmm9            # 2*s1
        addsd   %xmm9, %xmm9            # 4*s1
        addsd   %xmm1, %xmm9            # 5*s1
        movapd  %xmm2, %xmm10
        addsd   %xmm10, %xmm10          # 2*s2
        addsd   %xmm10, %xmm9           # 5*s1 + 2*s2
        subsd   %xmm0, %xmm9
        mulsd   .Lsixth(%rip), %xmm9    # v1
        movapd  %xmm6, %xmm15           # l = w1
        mulsd   %xmm9, %xmm15           #     * v1

        movapd  %xmm2, %xmm9
        addsd   %xmm9, %xmm9            # 2*s2
        addsd   %xmm9, %xmm9            # 4*s2
        addsd   %xmm2, %xmm9            # 5*s2
        movapd  %xmm1, %xmm10
        addsd   %xmm10, %xmm10          # 2*s1
        addsd   %xmm10, %xmm9           # 5*s2 + 2*s1
        subsd   %xmm3, %xmm9
        mulsd   .Lsixth(%rip), %xmm9    # v2
        mulsd   %xmm7, %xmm9            # w2 * v2
        addsd   %xmm9, %xmm15

        movapd  %xmm2, %xmm9
        addsd   %xmm9, %xmm9            # 2*s2
        movapd  %xmm9, %xmm10
        addsd   %xmm10, %xmm10          # 4*s2
        addsd   %xmm10, %xmm10          # 8*s2
        addsd   %xmm9, %xmm10           # 10*s2
        addsd   %xmm2, %xmm10           # 11*s2
        movapd  %xmm3, %xmm11
        addsd   %xmm11, %xmm11          # 2*s3
        movapd  %xmm11, %xmm9
        addsd   %xmm9, %xmm9            # 4*s3
        addsd   %xmm11, %xmm9           # 6*s3
        addsd   %xmm3, %xmm9            # 7*s3
        subsd   %xmm9, %xmm10           # 11*s2 - 7*s3
        movapd  %xmm4, %xmm9
        addsd   %xmm9, %xmm9            # 2*s4
        addsd   %xmm9, %xmm10
        mulsd   .Lsixth(%rip), %xmm10   # v3
        mulsd   %xmm8, %xmm10           # w3 * v3
        addsd   %xmm10, %xmm15          # l  (pre-blend)

        # l = s2 + f*(l - s2)
        subsd   %xmm2, %xmm15
        mulsd   %xmm5, %xmm15
        addsd   %xmm2, %xmm15

        # ---- limiter: if (r-s2)*(s2-l) <= 0 then r = l = s2 ----
        movsd   16(%rsp), %xmm10        # blended r
        movapd  %xmm10, %xmm11
        subsd   %xmm2, %xmm11           # r - s2
        movapd  %xmm2, %xmm9
        subsd   %xmm15, %xmm9           # s2 - l
        mulsd   %xmm9, %xmm11           # product
        pxor    %xmm9, %xmm9
        comisd  %xmm9, %xmm11           # compare product with 0.0
        jbe     .Lreset
        movsd   %xmm10, (%r8,%r10)      # qp[7*i+v] = r
        movsd   %xmm15, (%rcx,%r10)     # qm[7*i+v] = l
        jmp     .Lnextv
.Lreset:
        movsd   %xmm2, (%r8,%r10)       # qp[7*i+v] = s2
        movsd   %xmm2, (%rcx,%r10)      # qm[7*i+v] = s2
.Lnextv:
        add     $8, %r10                # next variable
        cmp     $56, %r10               # 7 variables done?
        jb      .Lvloop

        # ---- floors: density >= smalldens, pressure >= smallpres ----
        movsd   (%rsp), %xmm5
        maxsd   (%r8), %xmm5
        movsd   %xmm5, (%r8)            # qp density
        movsd   8(%rsp), %xmm5
        maxsd   32(%r8), %xmm5
        movsd   %xmm5, 32(%r8)          # qp pressure
        movsd   (%rsp), %xmm5
        maxsd   (%rcx), %xmm5
        movsd   %xmm5, (%rcx)           # qm density
        movsd   8(%rsp), %xmm5
        maxsd   32(%rcx), %xmm5
        movsd   %xmm5, 32(%rcx)         # qm pressure

        # ---- advance to next cell ----
        add     $56, %rsi
        add     $8, %rdx
        add     $56, %rcx
        add     $56, %r8
        dec     %r9
        jne     .Lcell

.Ldone:
        add     $48, %rsp
        ret
        .size   spark_weno, .-spark_weno
