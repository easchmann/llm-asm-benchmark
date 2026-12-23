# spark_weno: WENO reconstruction of the primitive state onto cell faces.
#
#   void spark_weno(long n, const double *q, const double *flat,
#                   double smalldens, double smallpres,
#                   double *qm, double *qp);
#
# System V AMD64:
#   rdi = n, rsi = q, rdx = flat,
#   xmm0 = smalldens, xmm1 = smallpres,
#   rcx = qm, r8 = qp
#
# Only SSE2 instructions are used (all scalar double precision), so the code
# runs on any x86-64 Linux host.

        .text
        .p2align 4
        .globl  spark_weno
        .type   spark_weno, @function
spark_weno:
        # Park smalldens / smallpres on the stack; the registers are reused.
        subq    $16, %rsp
        movsd   %xmm0, (%rsp)           # smalldens
        movsd   %xmm1, 8(%rsp)          # smallpres

        # xmm0 = abs mask, xmm1 = 1.0 (used all over the body)
        movabs  $0x7FFFFFFFFFFFFFFF, %rax
        movq    %rax, %xmm0
        movsd   .Lone(%rip), %xmm1

        movq    %rcx, %r9               # running qm pointer
        movq    %r8, %r11               # running qp pointer
        movq    %rsi, %r10              # running q pointer (q + 56*i + 8*v)
        # rdx = running flat pointer (flat + 8*i)

        test    %rdi, %rdi
        jle     .Ldone

.Louter:
        movl    $7, %ecx                # v = 0 .. 6

.Lvloop:
        # ---- s0..s4 : q[7*i+v] .. q[7*(i+4)+v] --------------------------
        movsd   (%r10),    %xmm2        # s0
        movsd   56(%r10),  %xmm3        # s1
        movsd   112(%r10), %xmm4        # s2
        movsd   168(%r10), %xmm5        # s3
        movsd   224(%r10), %xmm6        # s4

        # ---- b1 --------------------------------------------------------
        movsd   %xmm3, %xmm10
        addsd   %xmm10, %xmm10          # 2*s1
        movsd   %xmm2, %xmm11
        subsd   %xmm10, %xmm11          # s0 - 2*s1
        addsd   %xmm4, %xmm11           # t
        addsd   %xmm10, %xmm10          # 4*s1
        movsd   %xmm4, %xmm12
        addsd   %xmm4, %xmm12           # 2*s2
        addsd   %xmm4, %xmm12           # 3*s2
        movsd   %xmm2, %xmm13
        subsd   %xmm10, %xmm13          # s0 - 4*s1
        addsd   %xmm12, %xmm13          # u
        mulsd   %xmm11, %xmm11          # t*t
        mulsd   %xmm13, %xmm13          # u*u
        mulsd   .Lc13o12(%rip), %xmm11
        mulsd   .Lc025(%rip),   %xmm13
        addsd   %xmm13, %xmm11          # b1
        movsd   %xmm11, %xmm7

        # ---- b2 --------------------------------------------------------
        movsd   %xmm4, %xmm10
        addsd   %xmm10, %xmm10          # 2*s2
        movsd   %xmm3, %xmm11
        subsd   %xmm10, %xmm11          # s1 - 2*s2
        addsd   %xmm5, %xmm11           # t
        movsd   %xmm3, %xmm13
        subsd   %xmm5, %xmm13           # u = s1 - s3
        mulsd   %xmm11, %xmm11
        mulsd   %xmm13, %xmm13
        mulsd   .Lc13o12(%rip), %xmm11
        mulsd   .Lc025(%rip),   %xmm13
        addsd   %xmm13, %xmm11          # b2
        movsd   %xmm11, %xmm8

        # ---- b3 --------------------------------------------------------
        movsd   %xmm5, %xmm10
        addsd   %xmm10, %xmm10          # 2*s3
        movsd   %xmm4, %xmm11
        subsd   %xmm10, %xmm11          # s2 - 2*s3
        addsd   %xmm6, %xmm11           # t
        movsd   %xmm4, %xmm12
        addsd   %xmm4, %xmm12           # 2*s2
        addsd   %xmm4, %xmm12           # 3*s2
        movsd   %xmm5, %xmm13
        addsd   %xmm13, %xmm13          # 2*s3
        addsd   %xmm13, %xmm13          # 4*s3
        subsd   %xmm13, %xmm12          # 3*s2 - 4*s3
        addsd   %xmm6, %xmm12           # u
        mulsd   %xmm11, %xmm11
        mulsd   %xmm12, %xmm12
        mulsd   .Lc13o12(%rip), %xmm11
        mulsd   .Lc025(%rip),   %xmm12
        addsd   %xmm12, %xmm11          # b3
        movsd   %xmm11, %xmm9

        # ---- tau = |b1 - b3| -------------------------------------------
        movsd   %xmm7, %xmm10
        subsd   %xmm9, %xmm10
        andpd   %xmm0, %xmm10           # tau

        # ---- b1 = 1 + tau/(b1 + 1e-36) ---------------------------------
        movsd   %xmm7, %xmm11
        addsd   .Ltiny(%rip), %xmm11
        movsd   %xmm10, %xmm12
        divsd   %xmm11, %xmm12
        addsd   %xmm1, %xmm12
        movsd   %xmm12, %xmm7

        # ---- b2 = 1 + tau/(b2 + 1e-36) ---------------------------------
        movsd   %xmm8, %xmm11
        addsd   .Ltiny(%rip), %xmm11
        movsd   %xmm10, %xmm12
        divsd   %xmm11, %xmm12
        addsd   %xmm1, %xmm12
        movsd   %xmm12, %xmm8

        # ---- b3 = 1 + tau/(b3 + 1e-36) ---------------------------------
        movsd   %xmm9, %xmm11
        addsd   .Ltiny(%rip), %xmm11
        movsd   %xmm10, %xmm12
        divsd   %xmm11, %xmm12
        addsd   %xmm1, %xmm12
        movsd   %xmm12, %xmm9

        # ---- up (right-facing value) ------------------------------------
        movsd   %xmm7, %xmm11
        mulsd   .Lc01(%rip), %xmm11      # a1 = 0.1*b1
        movsd   %xmm8, %xmm12
        mulsd   .Lc06(%rip), %xmm12      # a2 = 0.6*b2
        movsd   %xmm9, %xmm13
        mulsd   .Lc03(%rip), %xmm13      # a3 = 0.3*b3
        movsd   %xmm11, %xmm14
        addsd   %xmm12, %xmm14
        addsd   %xmm13, %xmm14          # a1+a2+a3
        movsd   %xmm1, %xmm15
        divsd   %xmm14, %xmm15          # inv
        mulsd   %xmm15, %xmm11          # inv*a1
        mulsd   %xmm15, %xmm12          # inv*a2
        mulsd   %xmm15, %xmm13          # inv*a3

        # p1 * ((2/6)s0 + (-7/6)s1 + (11/6)s2)
        movsd   %xmm2, %xmm10
        mulsd   .Lc1o3(%rip), %xmm10
        movsd   %xmm3, %xmm14
        mulsd   .Lcn7o6(%rip), %xmm14
        addsd   %xmm14, %xmm10
        movsd   %xmm4, %xmm14
        mulsd   .Lc11o6(%rip), %xmm14
        addsd   %xmm14, %xmm10
        mulsd   %xmm10, %xmm11

        # p2 * ((-1/6)s1 + (5/6)s2 + (2/6)s3)
        movsd   %xmm3, %xmm10
        mulsd   .Lcn1o6(%rip), %xmm10
        movsd   %xmm4, %xmm14
        mulsd   .Lc5o6(%rip), %xmm14
        addsd   %xmm14, %xmm10
        movsd   %xmm5, %xmm14
        mulsd   .Lc1o3(%rip), %xmm14
        addsd   %xmm14, %xmm10
        mulsd   %xmm10, %xmm12

        # p3 * ((2/6)s2 + (5/6)s3 + (-1/6)s4)
        movsd   %xmm4, %xmm10
        mulsd   .Lc1o3(%rip), %xmm10
        movsd   %xmm5, %xmm14
        mulsd   .Lc5o6(%rip), %xmm14
        addsd   %xmm14, %xmm10
        movsd   %xmm6, %xmm14
        mulsd   .Lcn1o6(%rip), %xmm14
        addsd   %xmm14, %xmm10
        mulsd   %xmm10, %xmm13

        addsd   %xmm12, %xmm11          # term1 + term2
        addsd   %xmm13, %xmm11          # + term3  -> WENO up

        movsd   (%rdx), %xmm10          # f
        mulsd   %xmm10, %xmm11          # f * up
        movsd   %xmm1, %xmm14
        subsd   %xmm10, %xmm14          # 1 - f
        mulsd   %xmm4, %xmm14           # (1-f) * s2
        addsd   %xmm14, %xmm11          # up
        movsd   %xmm11, %xmm15          # keep up

        # ---- um (left-facing value) ------------------------------------
        movsd   %xmm7, %xmm11
        mulsd   .Lc03(%rip), %xmm11      # a1 = 0.3*b1
        movsd   %xmm8, %xmm12
        mulsd   .Lc06(%rip), %xmm12      # a2 = 0.6*b2
        movsd   %xmm9, %xmm13
        mulsd   .Lc01(%rip), %xmm13      # a3 = 0.1*b3
        movsd   %xmm11, %xmm14
        addsd   %xmm12, %xmm14
        addsd   %xmm13, %xmm14
        movsd   %xmm1, %xmm10
        divsd   %xmm14, %xmm10          # inv
        mulsd   %xmm10, %xmm11          # inv*a1
        mulsd   %xmm10, %xmm12          # inv*a2
        mulsd   %xmm10, %xmm13          # inv*a3

        # p1 * ((-1/6)s0 + (5/6)s1 + (2/6)s2)
        movsd   %xmm2, %xmm10
        mulsd   .Lcn1o6(%rip), %xmm10
        movsd   %xmm3, %xmm14
        mulsd   .Lc5o6(%rip), %xmm14
        addsd   %xmm14, %xmm10
        movsd   %xmm4, %xmm14
        mulsd   .Lc1o3(%rip), %xmm14
        addsd   %xmm14, %xmm10
        mulsd   %xmm10, %xmm11

        # p2 * ((2/6)s1 + (5/6)s2 + (-1/6)s3)
        movsd   %xmm3, %xmm10
        mulsd   .Lc1o3(%rip), %xmm10
        movsd   %xmm4, %xmm14
        mulsd   .Lc5o6(%rip), %xmm14
        addsd   %xmm14, %xmm10
        movsd   %xmm5, %xmm14
        mulsd   .Lcn1o6(%rip), %xmm14
        addsd   %xmm14, %xmm10
        mulsd   %xmm10, %xmm12

        # p3 * ((11/6)s2 + (-7/6)s3 + (2/6)s4)
        movsd   %xmm4, %xmm10
        mulsd   .Lc11o6(%rip), %xmm10
        movsd   %xmm5, %xmm14
        mulsd   .Lcn7o6(%rip), %xmm14
        addsd   %xmm14, %xmm10
        movsd   %xmm6, %xmm14
        mulsd   .Lc1o3(%rip), %xmm14
        addsd   %xmm14, %xmm10
        mulsd   %xmm10, %xmm13

        addsd   %xmm12, %xmm11          # term1 + term2
        addsd   %xmm13, %xmm11          # + term3  -> WENO um

        movsd   (%rdx), %xmm10          # f
        mulsd   %xmm10, %xmm11          # f * um
        movsd   %xmm1, %xmm14
        subsd   %xmm10, %xmm14          # 1 - f
        mulsd   %xmm4, %xmm14           # (1-f) * s2
        addsd   %xmm14, %xmm11          # um

        # ---- clip test: (up - s2) * (s2 - um) <= 0 ? --------------------
        movsd   %xmm15, %xmm10
        subsd   %xmm4, %xmm10           # up - s2
        movsd   %xmm4, %xmm14
        subsd   %xmm11, %xmm14          # s2 - um
        mulsd   %xmm14, %xmm10          # product
        xorpd   %xmm13, %xmm13          # 0.0
        ucomisd %xmm13, %xmm10
        jp      .Lstore                 # unordered -> keep values (C: false)
        jbe     .Lstoreclip             # product <= 0 -> both equal s2

.Lstore:
        movsd   %xmm15, (%r11)          # qp[7*i + v] = up
        movsd   %xmm11, (%r9)           # qm[7*i + v] = um
        jmp     .Lnextv

.Lstoreclip:
        movsd   %xmm4, (%r11)           # qp[7*i + v] = s2
        movsd   %xmm4, (%r9)            # qm[7*i + v] = s2

.Lnextv:
        addq    $8, %r10                # next v in q    (also on to next i)
        addq    $8, %r11                # next v in qp
        addq    $8, %r9                 # next v in qm
        decl    %ecx
        jnz     .Lvloop

        # ---- floor on density / pressure -------------------------------
        # pointers now look at cell i+1, so cell i is at -56(...); PRES at -24
        movsd   -56(%r11), %xmm2        # qp DENS
        movsd   (%rsp), %xmm3           # smalldens
        maxsd   %xmm3, %xmm2
        movsd   %xmm2, -56(%r11)

        movsd   -24(%r11), %xmm2        # qp PRES
        movsd   8(%rsp), %xmm3          # smallpres
        maxsd   %xmm3, %xmm2
        movsd   %xmm2, -24(%r11)

        movsd   -56(%r9), %xmm2         # qm DENS
        movsd   (%rsp), %xmm3
        maxsd   %xmm3, %xmm2
        movsd   %xmm2, -56(%r9)

        movsd   -24(%r9), %xmm2         # qm PRES
        movsd   8(%rsp), %xmm3
        maxsd   %xmm3, %xmm2
        movsd   %xmm2, -24(%r9)

        addq    $8, %rdx                # next flat[i]
        decq    %rdi
        jnz     .Louter

.Ldone:
        addq    $16, %rsp
        ret
        .size   spark_weno, .-spark_weno

        .section .rodata
        .p2align 3
.Lc13o12: .quad  0x3FF1555555555555      # 13.0/12.0
.Lc025:   .quad  0x3FD0000000000000      # 0.25
.Lone:    .quad  0x3FF0000000000000      # 1.0
.Lc01:    .quad  0x3FB999999999999A      # 0.1
.Lc03:    .quad  0x3FD3333333333333      # 0.3
.Lc06:    .quad  0x3FE3333333333333      # 0.6
.Lc1o3:   .quad  0x3FD5555555555555      # 2.0/6.0  (== 1/3)
.Lc5o6:   .quad  0x3FEAAAAAAAAAAAAB      # 5.0/6.0
.Lcn1o6:  .quad  0xBFC5555555555555      # -1.0/6.0
.Lcn7o6:  .quad  0xBFF2AAAAAAAAAAAB      # -7.0/6.0
.Lc11o6:  .quad  0x3FFD555555555555      # 11.0/6.0
.Ltiny:   .double 1e-36

        .section .note.GNU-stack,"",@progbits
