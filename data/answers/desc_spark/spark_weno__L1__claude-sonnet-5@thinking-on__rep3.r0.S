# spark_weno.S
# void spark_weno(long n, const double *q, const double *flat,
#                  double smalldens, double smallpres,
#                  double *qm, double *qp)
#
# SysV AMD64 calling convention:
#   rdi = n
#   rsi = q
#   rdx = flat
#   xmm0 = smalldens
#   xmm1 = smallpres
#   rcx = qm
#   r8  = qp

        .section .rodata
        .align 8
c13_12: .double 1.0833333333333333
c0_25:  .double 0.25
c2:     .double 2.0
c3:     .double 3.0
c4:     .double 4.0
c5:     .double 5.0
c6:     .double 6.0
c7:     .double 7.0
c11:    .double 11.0
ceps:   .double 1e-36
cone:   .double 1.0
czero:  .double 0.0
d1r:    .double 0.1
dmid:   .double 0.6
d3r:    .double 0.3
d1l:    .double 0.3
d3l:    .double 0.1

        .align 16
absmask:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff

        .text
        .globl spark_weno
        .type spark_weno,@function

# per-variable WENO reconstruction, off = byte offset of variable within a
# 56-byte cell block (0,8,16,24,32,40,48)
        .macro WENO_VAR off
        movsd   \off(%rsi), %xmm2        # s0
        movsd   56+\off(%rsi), %xmm3     # s1
        movsd   112+\off(%rsi), %xmm4    # s2
        movsd   168+\off(%rsi), %xmm5    # s3
        movsd   224+\off(%rsi), %xmm6    # s4

        # ---- b1 ----
        movapd  %xmm2, %xmm7
        subsd   %xmm3, %xmm7
        subsd   %xmm3, %xmm7
        addsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   c13_12(%rip), %xmm7

        movapd  %xmm3, %xmm8
        mulsd   c4(%rip), %xmm8
        movapd  %xmm2, %xmm9
        subsd   %xmm8, %xmm9
        movapd  %xmm4, %xmm8
        mulsd   c3(%rip), %xmm8
        addsd   %xmm8, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   c0_25(%rip), %xmm9

        addsd   %xmm9, %xmm7
        movapd  %xmm7, %xmm10            # b1

        # ---- b2 ----
        movapd  %xmm3, %xmm7
        subsd   %xmm4, %xmm7
        subsd   %xmm4, %xmm7
        addsd   %xmm5, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   c13_12(%rip), %xmm7

        movapd  %xmm3, %xmm8
        subsd   %xmm5, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   c0_25(%rip), %xmm8

        addsd   %xmm8, %xmm7
        movapd  %xmm7, %xmm11            # b2

        # ---- b3 ----
        movapd  %xmm4, %xmm7
        subsd   %xmm5, %xmm7
        subsd   %xmm5, %xmm7
        addsd   %xmm6, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   c13_12(%rip), %xmm7

        movapd  %xmm4, %xmm8
        mulsd   c3(%rip), %xmm8
        movapd  %xmm5, %xmm9
        mulsd   c4(%rip), %xmm9
        subsd   %xmm9, %xmm8
        addsd   %xmm6, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   c0_25(%rip), %xmm8

        addsd   %xmm8, %xmm7
        movapd  %xmm7, %xmm12            # b3

        # ---- tau = |b1 - b3| ----
        movapd  %xmm10, %xmm13
        subsd   %xmm12, %xmm13
        andpd   absmask(%rip), %xmm13

        # ---- c1, c2, c3 ----
        movapd  %xmm10, %xmm7
        addsd   ceps(%rip), %xmm7
        movapd  %xmm13, %xmm8
        divsd   %xmm7, %xmm8
        addsd   cone(%rip), %xmm8
        movapd  %xmm8, %xmm10            # c1

        movapd  %xmm11, %xmm7
        addsd   ceps(%rip), %xmm7
        movapd  %xmm13, %xmm8
        divsd   %xmm7, %xmm8
        addsd   cone(%rip), %xmm8
        movapd  %xmm8, %xmm11            # c2

        movapd  %xmm12, %xmm7
        addsd   ceps(%rip), %xmm7
        movapd  %xmm13, %xmm8
        divsd   %xmm7, %xmm8
        addsd   cone(%rip), %xmm8
        movapd  %xmm8, %xmm12            # c3

        # ---- right-face weights ----
        movapd  %xmm10, %xmm7
        mulsd   d1r(%rip), %xmm7
        movapd  %xmm11, %xmm8
        mulsd   dmid(%rip), %xmm8
        movapd  %xmm12, %xmm9
        mulsd   d3r(%rip), %xmm9

        movapd  %xmm7, %xmm13
        addsd   %xmm8, %xmm13
        addsd   %xmm9, %xmm13

        divsd   %xmm13, %xmm7            # w1
        divsd   %xmm13, %xmm8            # w2
        divsd   %xmm13, %xmm9            # w3

        # r = w1*(2 s0 - 7 s1 + 11 s2)/6 + w2*(-s1+5 s2+2 s3)/6
        #     + w3*(2 s2+5 s3 - s4)/6
        movapd  %xmm2, %xmm14
        mulsd   c2(%rip), %xmm14
        movapd  %xmm3, %xmm15
        mulsd   c7(%rip), %xmm15
        subsd   %xmm15, %xmm14
        movapd  %xmm4, %xmm15
        mulsd   c11(%rip), %xmm15
        addsd   %xmm15, %xmm14
        divsd   c6(%rip), %xmm14
        mulsd   %xmm7, %xmm14
        movapd  %xmm14, %xmm1             # r

        movapd  %xmm4, %xmm14
        mulsd   c5(%rip), %xmm14
        movapd  %xmm5, %xmm15
        mulsd   c2(%rip), %xmm15
        addsd   %xmm15, %xmm14
        subsd   %xmm3, %xmm14
        divsd   c6(%rip), %xmm14
        mulsd   %xmm8, %xmm14
        addsd   %xmm14, %xmm1

        movapd  %xmm4, %xmm14
        mulsd   c2(%rip), %xmm14
        movapd  %xmm5, %xmm15
        mulsd   c5(%rip), %xmm15
        addsd   %xmm15, %xmm14
        subsd   %xmm6, %xmm14
        divsd   c6(%rip), %xmm14
        mulsd   %xmm9, %xmm14
        addsd   %xmm14, %xmm1             # r final

        # ---- left-face weights ----
        movapd  %xmm10, %xmm7
        mulsd   d1l(%rip), %xmm7
        movapd  %xmm11, %xmm8
        mulsd   dmid(%rip), %xmm8
        movapd  %xmm12, %xmm9
        mulsd   d3l(%rip), %xmm9

        movapd  %xmm7, %xmm13
        addsd   %xmm8, %xmm13
        addsd   %xmm9, %xmm13

        divsd   %xmm13, %xmm7
        divsd   %xmm13, %xmm8
        divsd   %xmm13, %xmm9

        # l = w1*(-s0+5 s1+2 s2)/6 + w2*(2 s1+5 s2 - s3)/6
        #     + w3*(11 s2 - 7 s3 + 2 s4)/6
        movapd  %xmm3, %xmm14
        mulsd   c5(%rip), %xmm14
        movapd  %xmm4, %xmm15
        mulsd   c2(%rip), %xmm15
        addsd   %xmm15, %xmm14
        subsd   %xmm2, %xmm14
        divsd   c6(%rip), %xmm14
        mulsd   %xmm7, %xmm14
        movapd  %xmm14, %xmm0             # l

        movapd  %xmm3, %xmm14
        mulsd   c2(%rip), %xmm14
        movapd  %xmm4, %xmm15
        mulsd   c5(%rip), %xmm15
        addsd   %xmm15, %xmm14
        subsd   %xmm5, %xmm14
        divsd   c6(%rip), %xmm14
        mulsd   %xmm8, %xmm14
        addsd   %xmm14, %xmm0

        movapd  %xmm4, %xmm14
        mulsd   c11(%rip), %xmm14
        movapd  %xmm5, %xmm15
        mulsd   c7(%rip), %xmm15
        subsd   %xmm15, %xmm14
        movapd  %xmm6, %xmm15
        mulsd   c2(%rip), %xmm15
        addsd   %xmm15, %xmm14
        divsd   c6(%rip), %xmm14
        mulsd   %xmm9, %xmm14
        addsd   %xmm14, %xmm0             # l final

        # ---- blend with flatness: r <- f*r+(1-f)*s2 ; l <- f*l+(1-f)*s2 ----
        movsd   16(%rsp), %xmm2           # f
        movsd   24(%rsp), %xmm3           # 1-f

        mulsd   %xmm2, %xmm1
        movapd  %xmm4, %xmm14
        mulsd   %xmm3, %xmm14
        addsd   %xmm14, %xmm1

        mulsd   %xmm2, %xmm0
        movapd  %xmm4, %xmm14
        mulsd   %xmm3, %xmm14
        addsd   %xmm14, %xmm0

        # ---- monotonicity check ----
        movapd  %xmm1, %xmm14
        subsd   %xmm4, %xmm14             # r - s2
        movapd  %xmm4, %xmm15
        subsd   %xmm0, %xmm15             # s2 - l
        mulsd   %xmm15, %xmm14            # product

        comisd  czero(%rip), %xmm14
        ja      1f
        movapd  %xmm4, %xmm1
        movapd  %xmm4, %xmm0
1:
        movsd   %xmm0, \off(%rcx)
        movsd   %xmm1, \off(%r8)
        .endm

spark_weno:
        sub     $32, %rsp
        movsd   %xmm0, (%rsp)            # smalldens
        movsd   %xmm1, 8(%rsp)           # smallpres

.Lloop:
        movsd   (%rdx), %xmm2            # f
        movsd   %xmm2, 16(%rsp)
        movsd   cone(%rip), %xmm3
        subsd   %xmm2, %xmm3             # 1 - f
        movsd   %xmm3, 24(%rsp)

        WENO_VAR 0
        WENO_VAR 8
        WENO_VAR 16
        WENO_VAR 24
        WENO_VAR 32
        WENO_VAR 40
        WENO_VAR 48

        # clamp density (offset 0) and pressure (offset 32)
        movsd   (%rcx), %xmm0
        maxsd   (%rsp), %xmm0
        movsd   %xmm0, (%rcx)

        movsd   (%r8), %xmm0
        maxsd   (%rsp), %xmm0
        movsd   %xmm0, (%r8)

        movsd   32(%rcx), %xmm0
        maxsd   8(%rsp), %xmm0
        movsd   %xmm0, 32(%rcx)

        movsd   32(%r8), %xmm0
        maxsd   8(%rsp), %xmm0
        movsd   %xmm0, 32(%r8)

        add     $56, %rsi
        add     $8, %rdx
        add     $56, %rcx
        add     $56, %r8
        dec     %rdi
        jnz     .Lloop

        add     $32, %rsp
        ret

        .size spark_weno, .-spark_weno
