# x86-64 (System V, GNU assembler, AT&T syntax) implementation of
#
#   void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
#                       double tiny, double smalldens, double smallpres,
#                       double cvisc, double *flux);
#
# Self contained: no external calls (sqrt is done with the sqrtsd instruction).
#
# Stack frame (offsets from %rsp) used by the main routine:
#   0   prevp[7]      (qm of the previous cell becomes the left state)
#   56  qm[7]
#   112 qp[7]
#   168 tiny, 176 smalldens, 184 smallpres, 192 cvisc
#   200 f  (flattening factor)
#   208 b1, 216 b2, 224 b3, 232 tau, 240 up, 248 um      (reconstruction scratch)
#   256 UL[5], 296 UR[5], 336 FL[5], 376 FR[5], 416 US[5] (Riemann solver)
#   528 SL   536 SR   544 qs   552 nL   560 dL   568 nR   576 dR   584 ps   592 S
#   600 hll flag

        .text
        .p2align 4

        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $608, %rsp

        movsd   %xmm0, 168(%rsp)        # tiny
        movsd   %xmm1, 176(%rsp)        # smalldens
        movsd   %xmm2, 184(%rsp)        # smallpres
        movsd   %xmm3, 192(%rsp)        # cvisc
        movq    %rdi, %r12              # n
        movq    %rsi, %r13              # q
        movq    %rdx, %r14              # shock
        movq    %rcx, %rbx              # hybrid
        movq    %r8,  %r15              # flux
        movq    $-1,  %rbp              # c = -1

.Lloop:

        # ===================== flattening(q, c) =====================
        movsd   .Lone(%rip), %xmm10     # m = 1.0
        leaq    -1(%rbp), %r8           # ii = c-1
        leaq     1(%rbp), %r10          # limit = c+1

.Lflat_loop:
        movq    %r8, %rax
        imulq   $56, %rax, %rax
        leaq    224(%r13,%rax), %r9     # &Q(ii,0)

        movsd   88(%r9), %xmm1          # Q(ii+1,PRES)
        subsd   -24(%r9), %xmm1         # - Q(ii-1,PRES)     -> dp
        movsd   144(%r9), %xmm3         # Q(ii+2,PRES)
        subsd   -80(%r9), %xmm3         # - Q(ii-2,PRES)     -> dp2
        andpd   .Labs(%rip), %xmm1      # ad
        andpd   .Labs(%rip), %xmm3      # ad2

        movapd  %xmm3, %xmm2
        maxsd   .LoneM99(%rip), %xmm2   # max(ad2, 1e-99)
        movapd  %xmm1, %xmm4
        divsd   %xmm2, %xmm4            # beta

        movsd   40(%r9), %xmm5          # GAMC
        mulsd   32(%r9), %xmm5          # * PRES
        divsd   %xmm5, %xmm1            # z = ad / (gamc*pres)

        movsd   .Lzero85(%rip), %xmm5
        subsd   %xmm4, %xmm5            # 0.85 - beta
        movsd   .Lzero85(%rip), %xmm6
        subsd   .Lzero75(%rip), %xmm6   # 0.85 - 0.75
        divsd   %xmm6, %xmm5            # f
        minsd   .Lone(%rip), %xmm5
        maxsd   .Lzero(%rip), %xmm5

        movsd   64(%r9), %xmm7          # Q(ii+1,VELX)
        ucomisd -48(%r9), %xmm7         # ? Q(ii-1,VELX)
        jb      .Lflat_fz
        movsd   .Lone(%rip), %xmm5      # f = 1.0
        jmp     .Lflat_min
.Lflat_fz:
        movsd   .Lzero75(%rip), %xmm6
        subsd   %xmm1, %xmm6            # 0.75 - z
        divsd   .Lhalf(%rip), %xmm6     # /(0.75 - 0.25)
        minsd   .Lone(%rip), %xmm6
        maxsd   .Lzero(%rip), %xmm6     # fz
        maxsd   %xmm6, %xmm5            # f = max(f, fz)
.Lflat_min:
        minsd   %xmm5, %xmm10           # m = min(m, f)
        incq    %r8
        cmpq    %r10, %r8
        jle     .Lflat_loop
        movsd   %xmm10, 200(%rsp)       # f

        # =================== reconstruct(q, c, f) ===================
        movq    %rbp, %rax
        imulq   $56, %rax, %rax
        leaq    224(%r13,%rax), %r8     # &Q(c,0)          (s2 for v = 0)
        leaq    56(%rsp), %r9           # qm
        leaq    112(%rsp), %r10         # qp
        movl    $7, %r11d

.Lv_loop:
        movsd   -112(%r8), %xmm0        # s0
        movsd   -56(%r8), %xmm1         # s1
        movsd   0(%r8), %xmm2           # s2
        movsd   56(%r8), %xmm3          # s3
        movsd   112(%r8), %xmm4         # s4

        # ---- b1 ----
        movsd   .Ltwo(%rip), %xmm5
        mulsd   %xmm1, %xmm5            # 2*s1
        movapd  %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6            # t
        movsd   .Lfour(%rip), %xmm5
        mulsd   %xmm1, %xmm5            # 4*s1
        movapd  %xmm0, %xmm7
        subsd   %xmm5, %xmm7
        movsd   .Lthree(%rip), %xmm5
        mulsd   %xmm2, %xmm5            # 3*s2
        addsd   %xmm5, %xmm7            # u
        movapd  %xmm6, %xmm5
        mulsd   %xmm6, %xmm5
        mulsd   .Lc1312(%rip), %xmm5
        movapd  %xmm7, %xmm8
        mulsd   %xmm7, %xmm8
        mulsd   .Lzero25(%rip), %xmm8
        addsd   %xmm8, %xmm5
        movsd   %xmm5, 208(%rsp)        # b1

        # ---- b2 ----
        movsd   .Ltwo(%rip), %xmm5
        mulsd   %xmm2, %xmm5            # 2*s2
        movapd  %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6            # t
        movapd  %xmm1, %xmm7
        subsd   %xmm3, %xmm7            # u = s1-s3
        movapd  %xmm6, %xmm5
        mulsd   %xmm6, %xmm5
        mulsd   .Lc1312(%rip), %xmm5
        movapd  %xmm7, %xmm8
        mulsd   %xmm7, %xmm8
        mulsd   .Lzero25(%rip), %xmm8
        addsd   %xmm8, %xmm5
        movsd   %xmm5, 216(%rsp)        # b2

        # ---- b3 ----
        movsd   .Ltwo(%rip), %xmm5
        mulsd   %xmm3, %xmm5            # 2*s3
        movapd  %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6            # t
        movsd   .Lthree(%rip), %xmm5
        mulsd   %xmm2, %xmm5            # 3*s2
        movsd   .Lfour(%rip), %xmm7
        mulsd   %xmm3, %xmm7            # 4*s3
        subsd   %xmm7, %xmm5
        addsd   %xmm4, %xmm5            # u
        movapd  %xmm6, %xmm8
        mulsd   %xmm6, %xmm8
        mulsd   .Lc1312(%rip), %xmm8
        movapd  %xmm5, %xmm7
        mulsd   %xmm5, %xmm7
        mulsd   .Lzero25(%rip), %xmm7
        addsd   %xmm7, %xmm8
        movsd   %xmm8, 224(%rsp)        # b3

        # ---- tau and modified betas ----
        movsd   208(%rsp), %xmm5
        subsd   %xmm8, %xmm5            # b1 - b3
        andpd   .Labs(%rip), %xmm5
        movsd   %xmm5, 232(%rsp)        # tau

        movsd   208(%rsp), %xmm6
        addsd   .LoneM36(%rip), %xmm6
        movsd   232(%rsp), %xmm7
        divsd   %xmm6, %xmm7
        addsd   .Lone(%rip), %xmm7
        movsd   %xmm7, 208(%rsp)        # b1'

        movsd   216(%rsp), %xmm6
        addsd   .LoneM36(%rip), %xmm6
        movsd   232(%rsp), %xmm7
        divsd   %xmm6, %xmm7
        addsd   .Lone(%rip), %xmm7
        movsd   %xmm7, 216(%rsp)        # b2'

        movsd   224(%rsp), %xmm6
        addsd   .LoneM36(%rip), %xmm6
        movsd   232(%rsp), %xmm7
        divsd   %xmm6, %xmm7
        addsd   .Lone(%rip), %xmm7
        movsd   %xmm7, 224(%rsp)        # b3'

        # ---- up ----
        movsd   208(%rsp), %xmm11
        mulsd   .Lc01(%rip), %xmm11     # a1
        movsd   216(%rsp), %xmm12
        mulsd   .Lc06(%rip), %xmm12     # a2
        movsd   224(%rsp), %xmm13
        mulsd   .Lc03(%rip), %xmm13     # a3
        movapd  %xmm11, %xmm14
        addsd   %xmm12, %xmm14
        addsd   %xmm13, %xmm14
        movsd   .Lone(%rip), %xmm15
        divsd   %xmm14, %xmm15          # inv

        movapd  %xmm15, %xmm5
        mulsd   %xmm11, %xmm5
        movsd   .Lc26(%rip), %xmm6
        mulsd   %xmm0, %xmm6
        movsd   .Lcm76(%rip), %xmm7
        mulsd   %xmm1, %xmm7
        addsd   %xmm7, %xmm6
        movsd   .Lc116(%rip), %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm6, %xmm5            # term1

        movapd  %xmm15, %xmm6
        mulsd   %xmm12, %xmm6
        movsd   .Lcm16(%rip), %xmm7
        mulsd   %xmm1, %xmm7
        movsd   .Lc56(%rip), %xmm8
        mulsd   %xmm2, %xmm8
        addsd   %xmm8, %xmm7
        movsd   .Lc26(%rip), %xmm8
        mulsd   %xmm3, %xmm8
        addsd   %xmm8, %xmm7
        mulsd   %xmm7, %xmm6
        addsd   %xmm6, %xmm5            # term2

        movapd  %xmm15, %xmm6
        mulsd   %xmm13, %xmm6
        movsd   .Lc26(%rip), %xmm7
        mulsd   %xmm2, %xmm7
        movsd   .Lc56(%rip), %xmm8
        mulsd   %xmm3, %xmm8
        addsd   %xmm8, %xmm7
        movsd   .Lcm16(%rip), %xmm8
        mulsd   %xmm4, %xmm8
        addsd   %xmm8, %xmm7
        mulsd   %xmm7, %xmm6
        addsd   %xmm6, %xmm5            # up

        movsd   200(%rsp), %xmm6
        mulsd   %xmm5, %xmm6
        movsd   .Lone(%rip), %xmm7
        subsd   200(%rsp), %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm6            # up = f*up + (1-f)*s2
        movsd   %xmm6, 240(%rsp)

        # ---- um ----
        movsd   208(%rsp), %xmm11
        mulsd   .Lc03(%rip), %xmm11
        movsd   216(%rsp), %xmm12
        mulsd   .Lc06(%rip), %xmm12
        movsd   224(%rsp), %xmm13
        mulsd   .Lc01(%rip), %xmm13
        movapd  %xmm11, %xmm14
        addsd   %xmm12, %xmm14
        addsd   %xmm13, %xmm14
        movsd   .Lone(%rip), %xmm15
        divsd   %xmm14, %xmm15          # inv

        movapd  %xmm15, %xmm5
        mulsd   %xmm11, %xmm5
        movsd   .Lcm16(%rip), %xmm6
        mulsd   %xmm0, %xmm6
        movsd   .Lc56(%rip), %xmm7
        mulsd   %xmm1, %xmm7
        addsd   %xmm7, %xmm6
        movsd   .Lc26(%rip), %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm6, %xmm5            # term1

        movapd  %xmm15, %xmm6
        mulsd   %xmm12, %xmm6
        movsd   .Lc26(%rip), %xmm7
        mulsd   %xmm1, %xmm7
        movsd   .Lc56(%rip), %xmm8
        mulsd   %xmm2, %xmm8
        addsd   %xmm8, %xmm7
        movsd   .Lcm16(%rip), %xmm8
        mulsd   %xmm3, %xmm8
        addsd   %xmm8, %xmm7
        mulsd   %xmm7, %xmm6
        addsd   %xmm6, %xmm5            # term2

        movapd  %xmm15, %xmm6
        mulsd   %xmm13, %xmm6
        movsd   .Lc116(%rip), %xmm7
        mulsd   %xmm2, %xmm7
        movsd   .Lcm76(%rip), %xmm8
        mulsd   %xmm3, %xmm8
        addsd   %xmm8, %xmm7
        movsd   .Lc26(%rip), %xmm8
        mulsd   %xmm4, %xmm8
        addsd   %xmm8, %xmm7
        mulsd   %xmm7, %xmm6
        addsd   %xmm6, %xmm5            # um

        movsd   200(%rsp), %xmm6
        mulsd   %xmm5, %xmm6
        movsd   .Lone(%rip), %xmm7
        subsd   200(%rsp), %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm6            # um = f*um + (1-f)*s2
        movsd   %xmm6, 248(%rsp)

        # ---- clipping ----
        movsd   240(%rsp), %xmm5
        subsd   %xmm2, %xmm5            # up - s2
        movsd   %xmm2, %xmm6
        subsd   248(%rsp), %xmm6        # s2 - um
        mulsd   %xmm6, %xmm5            # (up-s2)*(s2-um)
        ucomisd .Lzero(%rip), %xmm5
        ja      .Lnoclamp
        jp      .Lnoclamp
        movapd  %xmm2, %xmm5
        movsd   %xmm5, 240(%rsp)        # up = s2
        movsd   %xmm5, 248(%rsp)        # um = s2
.Lnoclamp:
        movsd   240(%rsp), %xmm5
        movsd   %xmm5, (%r10)           # qp[v]
        movsd   248(%rsp), %xmm5
        movsd   %xmm5, (%r9)            # qm[v]

        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        decl    %r11d
        jnz     .Lv_loop

        # density / pressure floors
        movsd   176(%rsp), %xmm1
        movsd   112(%rsp), %xmm2
        ucomisd %xmm1, %xmm2
        jae     .Lcq1
        movsd   %xmm1, 112(%rsp)
.Lcq1:  movsd   184(%rsp), %xmm1
        movsd   144(%rsp), %xmm2
        ucomisd %xmm1, %xmm2
        jae     .Lcq2
        movsd   %xmm1, 144(%rsp)
.Lcq2:  movsd   176(%rsp), %xmm1
        movsd   56(%rsp), %xmm2
        ucomisd %xmm1, %xmm2
        jae     .Lcq3
        movsd   %xmm1, 56(%rsp)
.Lcq3:  movsd   184(%rsp), %xmm1
        movsd   88(%rsp), %xmm2
        ucomisd %xmm1, %xmm2
        jae     .Lcq4
        movsd   %xmm1, 88(%rsp)
.Lcq4:

        # =================== Riemann flux (only c >= 0) ===================
        cmpq    $0, %rbp
        jl      .Lcopy_prev

        # hll flag = hybrid && (shock[c] || shock[c+1])
        xorl    %r11d, %r11d
        testq   %rbx, %rbx
        je      .Lhllset
        movq    (%r14,%rbp,8), %rax
        orq     8(%r14,%rbp,8), %rax
        setne   %al
        movzbl  %al, %r11d
.Lhllset:
        movl    %r11d, 600(%rsp)

        # F pointer
        movq    %rbp, %rax
        imulq   $40, %rax, %rax
        leaq    (%r15,%rax), %rdi       # F

        # ---- tiny test ----
        movsd   0(%rsp), %xmm1          # rL
        movsd   56(%rsp), %xmm4         # rR
        movsd   32(%rsp), %xmm3         # pL
        movsd   88(%rsp), %xmm6         # pR
        movsd   168(%rsp), %xmm7        # tiny

        ucomisd %xmm7, %xmm1
        jae     .Lchk_rR
        ucomisd .Lzero(%rip), %xmm1
        ja      .Lflux_zero
.Lchk_rR:
        ucomisd %xmm7, %xmm4
        jae     .Lchk_pL
        ucomisd .Lzero(%rip), %xmm4
        ja      .Lflux_zero
.Lchk_pL:
        ucomisd %xmm7, %xmm3
        jae     .Lchk_pR
        ucomisd .Lzero(%rip), %xmm3
        ja      .Lflux_zero
.Lchk_pR:
        ucomisd %xmm7, %xmm6
        jae     .Lchk_done
        ucomisd .Lzero(%rip), %xmm6
        ja      .Lflux_zero
.Lchk_done:

        # ---- wave speeds ----
        movsd   40(%rsp), %xmm8         # L[GAMC]
        mulsd   %xmm3, %xmm8
        divsd   %xmm1, %xmm8
        sqrtsd  %xmm8, %xmm8            # cL
        movsd   96(%rsp), %xmm9         # R[GAMC]
        mulsd   %xmm6, %xmm9
        divsd   %xmm4, %xmm9
        sqrtsd  %xmm9, %xmm9            # cR

        movsd   8(%rsp), %xmm10         # uL
        movsd   64(%rsp), %xmm11        # uR
        movapd  %xmm10, %xmm12
        subsd   %xmm8, %xmm12           # uL-cL
        movapd  %xmm11, %xmm13
        subsd   %xmm9, %xmm13           # uR-cR
        movapd  %xmm12, %xmm14
        minsd   %xmm13, %xmm14          # SL
        movsd   %xmm14, 528(%rsp)
        movapd  %xmm10, %xmm12
        addsd   %xmm8, %xmm12           # uL+cL
        movapd  %xmm11, %xmm13
        addsd   %xmm9, %xmm13           # uR+cR
        maxsd   %xmm13, %xmm12          # SR
        movsd   %xmm12, 536(%rsp)

        # ---- UL, FL ----
        movsd   0(%rsp), %xmm0          # rL
        movsd   8(%rsp), %xmm1          # uL
        movsd   16(%rsp), %xmm2         # vL
        movsd   24(%rsp), %xmm3         # wL
        movsd   32(%rsp), %xmm4         # pL

        movsd   %xmm0, 256(%rsp)        # UL[0]
        movapd  %xmm0, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 264(%rsp)        # UL[1]
        movapd  %xmm0, %xmm5
        mulsd   %xmm2, %xmm5
        movsd   %xmm5, 272(%rsp)        # UL[2]
        movapd  %xmm0, %xmm5
        mulsd   %xmm3, %xmm5
        movsd   %xmm5, 280(%rsp)        # UL[3]
        movapd  %xmm1, %xmm5
        mulsd   %xmm1, %xmm5
        movapd  %xmm2, %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        movapd  %xmm3, %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5            # u2L
        movapd  %xmm0, %xmm6
        mulsd   .Lhalf(%rip), %xmm6
        mulsd   %xmm5, %xmm6
        addsd   48(%rsp), %xmm6         # + L[RHOE]
        movsd   %xmm6, 288(%rsp)        # UL[4]

        movapd  %xmm0, %xmm7
        mulsd   %xmm1, %xmm7            # rL*uL
        movsd   %xmm7, 336(%rsp)        # FL[0]
        movapd  %xmm7, %xmm8
        mulsd   %xmm1, %xmm8
        addsd   %xmm4, %xmm8
        movsd   %xmm8, 344(%rsp)        # FL[1]
        movapd  %xmm7, %xmm8
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, 352(%rsp)        # FL[2]
        movapd  %xmm7, %xmm8
        mulsd   %xmm3, %xmm8
        movsd   %xmm8, 360(%rsp)        # FL[3]
        movsd   288(%rsp), %xmm8
        addsd   %xmm4, %xmm8
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, 368(%rsp)        # FL[4]

        # ---- UR, FR ----
        movsd   56(%rsp), %xmm0         # rR
        movsd   64(%rsp), %xmm1         # uR
        movsd   72(%rsp), %xmm2         # vR
        movsd   80(%rsp), %xmm3         # wR
        movsd   88(%rsp), %xmm4         # pR

        movsd   %xmm0, 296(%rsp)        # UR[0]
        movapd  %xmm0, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 304(%rsp)        # UR[1]
        movapd  %xmm0, %xmm5
        mulsd   %xmm2, %xmm5
        movsd   %xmm5, 312(%rsp)        # UR[2]
        movapd  %xmm0, %xmm5
        mulsd   %xmm3, %xmm5
        movsd   %xmm5, 320(%rsp)        # UR[3]
        movapd  %xmm1, %xmm5
        mulsd   %xmm1, %xmm5
        movapd  %xmm2, %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        movapd  %xmm3, %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5            # u2R
        movapd  %xmm0, %xmm6
        mulsd   .Lhalf(%rip), %xmm6
        mulsd   %xmm5, %xmm6
        addsd   104(%rsp), %xmm6        # + R[RHOE]
        movsd   %xmm6, 328(%rsp)        # UR[4]

        movapd  %xmm0, %xmm7
        mulsd   %xmm1, %xmm7            # rR*uR
        movsd   %xmm7, 376(%rsp)        # FR[0]
        movapd  %xmm7, %xmm8
        mulsd   %xmm1, %xmm8
        addsd   %xmm4, %xmm8
        movsd   %xmm8, 384(%rsp)        # FR[1]
        movapd  %xmm7, %xmm8
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, 392(%rsp)        # FR[2]
        movapd  %xmm7, %xmm8
        mulsd   %xmm3, %xmm8
        movsd   %xmm8, 400(%rsp)        # FR[3]
        movsd   328(%rsp), %xmm8
        addsd   %xmm4, %xmm8
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, 408(%rsp)        # FR[4]

        # ---- solve ----
        cmpl    $0, 600(%rsp)
        jne     .L_hll

        # ------- Euler / two-state Riemann solver -------
        movsd   528(%rsp), %xmm0
        ucomisd .Lzero(%rip), %xmm0
        jae     .L_copy_FL              # SL >= 0

        movsd   528(%rsp), %xmm0
        subsd   8(%rsp), %xmm0          # nL = SL - uL
        movsd   %xmm0, 552(%rsp)
        movsd   536(%rsp), %xmm1
        subsd   64(%rsp), %xmm1         # nR = SR - uR
        movsd   %xmm1, 568(%rsp)

        movsd   0(%rsp), %xmm2
        mulsd   8(%rsp), %xmm2          # rL*uL
        movsd   56(%rsp), %xmm3
        mulsd   64(%rsp), %xmm3         # rR*uR

        movapd  %xmm3, %xmm4
        mulsd   %xmm1, %xmm4            # (rR*uR)*nR
        movapd  %xmm2, %xmm5
        mulsd   %xmm0, %xmm5            # (rL*uL)*nL
        subsd   %xmm5, %xmm4
        addsd   32(%rsp), %xmm4         # + pL
        subsd   88(%rsp), %xmm4         # - pR

        movsd   56(%rsp), %xmm5
        mulsd   %xmm1, %xmm5            # rR*nR
        movsd   0(%rsp), %xmm6
        mulsd   %xmm0, %xmm6            # rL*nL
        subsd   %xmm6, %xmm5

        movapd  %xmm4, %xmm7
        divsd   %xmm5, %xmm7            # qs
        movsd   %xmm7, 544(%rsp)

        movsd   528(%rsp), %xmm0
        subsd   %xmm7, %xmm0
        movsd   %xmm0, 560(%rsp)        # dL
        movsd   536(%rsp), %xmm0
        subsd   %xmm7, %xmm0
        movsd   %xmm0, 576(%rsp)        # dR

        movsd   0(%rsp), %xmm0
        mulsd   552(%rsp), %xmm0        # rL*nL
        movsd   %xmm7, %xmm1
        subsd   8(%rsp), %xmm1          # qs - uL
        mulsd   %xmm1, %xmm0
        addsd   32(%rsp), %xmm0         # + pL
        movsd   %xmm0, 584(%rsp)        # ps

        ucomisd .Lzero(%rip), %xmm7
        jae     .L_starL
        movsd   536(%rsp), %xmm0
        ucomisd .Lzero(%rip), %xmm0
        jae     .L_starR
        jmp     .L_copy_FR

.L_starL:
        movsd   528(%rsp), %xmm0
        movsd   %xmm0, 592(%rsp)        # S = SL
        movsd   256(%rsp), %xmm1
        mulsd   552(%rsp), %xmm1
        divsd   560(%rsp), %xmm1
        movsd   %xmm1, 416(%rsp)        # US[0]
        mulsd   544(%rsp), %xmm1
        movsd   %xmm1, 424(%rsp)        # US[1]
        movsd   272(%rsp), %xmm1
        mulsd   552(%rsp), %xmm1
        divsd   560(%rsp), %xmm1
        movsd   %xmm1, 432(%rsp)        # US[2]
        movsd   280(%rsp), %xmm1
        mulsd   552(%rsp), %xmm1
        divsd   560(%rsp), %xmm1
        movsd   %xmm1, 440(%rsp)        # US[3]
        movsd   288(%rsp), %xmm1
        mulsd   552(%rsp), %xmm1
        divsd   560(%rsp), %xmm1
        movsd   584(%rsp), %xmm2
        mulsd   544(%rsp), %xmm2        # ps*qs
        movsd   32(%rsp), %xmm3
        mulsd   8(%rsp), %xmm3          # pL*uL
        subsd   %xmm3, %xmm2
        divsd   560(%rsp), %xmm2
        addsd   %xmm2, %xmm1
        movsd   %xmm1, 448(%rsp)        # US[4]
        leaq    256(%rsp), %r8          # U  = UL
        leaq    336(%rsp), %r9          # FF = FL
        jmp     .L_final

.L_starR:
        movsd   536(%rsp), %xmm0
        movsd   %xmm0, 592(%rsp)        # S = SR
        movsd   296(%rsp), %xmm1
        mulsd   568(%rsp), %xmm1
        divsd   576(%rsp), %xmm1
        movsd   %xmm1, 416(%rsp)        # US[0]
        mulsd   544(%rsp), %xmm1
        movsd   %xmm1, 424(%rsp)        # US[1]
        movsd   312(%rsp), %xmm1
        mulsd   568(%rsp), %xmm1
        divsd   576(%rsp), %xmm1
        movsd   %xmm1, 432(%rsp)        # US[2]
        movsd   320(%rsp), %xmm1
        mulsd   568(%rsp), %xmm1
        divsd   576(%rsp), %xmm1
        movsd   %xmm1, 440(%rsp)        # US[3]
        movsd   328(%rsp), %xmm1
        mulsd   568(%rsp), %xmm1
        divsd   576(%rsp), %xmm1
        movsd   584(%rsp), %xmm2
        mulsd   544(%rsp), %xmm2        # ps*qs
        movsd   88(%rsp), %xmm3
        mulsd   64(%rsp), %xmm3         # pR*uR
        subsd   %xmm3, %xmm2
        divsd   576(%rsp), %xmm2
        addsd   %xmm2, %xmm1
        movsd   %xmm1, 448(%rsp)        # US[4]
        leaq    296(%rsp), %r8          # U  = UR
        leaq    376(%rsp), %r9          # FF = FR

.L_final:
        movsd   592(%rsp), %xmm0        # S
        xorl    %r10d, %r10d
.Lfinal_loop:
        movsd   416(%rsp,%r10,8), %xmm1 # US[v]
        subsd   (%r8,%r10,8), %xmm1     # - U[v]
        mulsd   %xmm0, %xmm1            # S*(US-U)
        addsd   (%r9,%r10,8), %xmm1     # + FF[v]
        movsd   %xmm1, (%rdi,%r10,8)
        incq    %r10
        cmpq    $5, %r10
        jl      .Lfinal_loop
        jmp     .L_postflux

        # ------- HLL -------
.L_hll:
        movsd   528(%rsp), %xmm0        # SL
        ucomisd .Lzero(%rip), %xmm0
        ja      .L_copy_FL              # SL > 0
        movsd   536(%rsp), %xmm1        # SR
        ucomisd .Lzero(%rip), %xmm1
        jb      .L_copy_FR              # SR < 0

        movapd  %xmm1, %xmm2
        subsd   %xmm0, %xmm2            # SR-SL
        movapd  %xmm1, %xmm3
        mulsd   %xmm0, %xmm3            # SR*SL
        xorl    %r8d, %r8d
.Lhll_loop:
        movsd   336(%rsp,%r8,8), %xmm4  # FL[v]
        mulsd   %xmm1, %xmm4            # SR*FL[v]
        movsd   376(%rsp,%r8,8), %xmm5  # FR[v]
        mulsd   %xmm0, %xmm5            # SL*FR[v]
        subsd   %xmm5, %xmm4
        movsd   296(%rsp,%r8,8), %xmm5  # UR[v]
        subsd   256(%rsp,%r8,8), %xmm5  # - UL[v]
        mulsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm4
        divsd   %xmm2, %xmm4
        movsd   %xmm4, (%rdi,%r8,8)
        incq    %r8
        cmpq    $5, %r8
        jl      .Lhll_loop
        jmp     .L_postflux

        # ------- F = FL -------
.L_copy_FL:
        movsd   336(%rsp), %xmm0
        movsd   %xmm0, 0(%rdi)
        movsd   344(%rsp), %xmm0
        movsd   %xmm0, 8(%rdi)
        movsd   352(%rsp), %xmm0
        movsd   %xmm0, 16(%rdi)
        movsd   360(%rsp), %xmm0
        movsd   %xmm0, 24(%rdi)
        movsd   368(%rsp), %xmm0
        movsd   %xmm0, 32(%rdi)
        jmp     .L_postflux

        # ------- F = FR -------
.L_copy_FR:
        movsd   376(%rsp), %xmm0
        movsd   %xmm0, 0(%rdi)
        movsd   384(%rsp), %xmm0
        movsd   %xmm0, 8(%rdi)
        movsd   392(%rsp), %xmm0
        movsd   %xmm0, 16(%rdi)
        movsd   400(%rsp), %xmm0
        movsd   %xmm0, 24(%rdi)
        movsd   408(%rsp), %xmm0
        movsd   %xmm0, 32(%rdi)
        jmp     .L_postflux

        # ------- F = 0 -------
.Lflux_zero:
        movq    $0, 0(%rdi)
        movq    $0, 8(%rdi)
        movq    $0, 16(%rdi)
        movq    $0, 24(%rdi)
        movq    $0, 32(%rdi)

        # ================ artificial viscosity ================
.L_postflux:
        movq    %rbp, %rax
        imulq   $56, %rax, %rax
        leaq    168(%r13,%rax), %rdi    # a = &Q(c-1,0)
        leaq    224(%r13,%rax), %rsi    # b = &Q(c,0)
        movq    %rbp, %rcx
        imulq   $40, %rcx, %rcx
        leaq    (%r15,%rcx), %r8        # F

        movsd   8(%rsi), %xmm0
        subsd   8(%rdi), %xmm0          # b[VELX] - a[VELX]
        mulsd   .Lminus1(%rip), %xmm0   # d = -(b[VELX]-a[VELX])

        movsd   .Lzero(%rip), %xmm1
        ucomisd .Lzero(%rip), %xmm0
        jbe     .Lav0
        movapd  %xmm0, %xmm1
.Lav0:  mulsd   192(%rsp), %xmm1        # avisc

        # ea = a[DENS]*0.5*(velx^2+vely^2+velz^2) + a[RHOE]
        movsd   8(%rdi), %xmm2
        mulsd   %xmm2, %xmm2
        movsd   16(%rdi), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   24(%rdi), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   0(%rdi), %xmm3
        mulsd   .Lhalf(%rip), %xmm3
        mulsd   %xmm2, %xmm3
        addsd   48(%rdi), %xmm3         # ea

        # eb = b[DENS]*0.5*(velx^2+vely^2+velz^2) + b[RHOE]
        movsd   8(%rsi), %xmm4
        mulsd   %xmm4, %xmm4
        movsd   16(%rsi), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4
        movsd   24(%rsi), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4
        movsd   0(%rsi), %xmm5
        mulsd   .Lhalf(%rip), %xmm5
        mulsd   %xmm4, %xmm5
        addsd   48(%rsi), %xmm5         # eb

        # F[0] = F[0] + avisc*(a[DENS] - b[DENS])
        movsd   0(%rdi), %xmm6
        subsd   0(%rsi), %xmm6
        mulsd   %xmm1, %xmm6
        addsd   0(%r8), %xmm6
        movsd   %xmm6, 0(%r8)

        # F[1] = F[1] + avisc*(aD*aVx - bD*bVx)
        movsd   0(%rdi), %xmm6
        mulsd   8(%rdi), %xmm6
        movsd   0(%rsi), %xmm7
        mulsd   8(%rsi), %xmm7
        subsd   %xmm7, %xmm6
        mulsd   %xmm1, %xmm6
        addsd   8(%r8), %xmm6
        movsd   %xmm6, 8(%r8)

        # F[2] = F[2] + avisc*(aD*aVy - bD*bVy)
        movsd   0(%rdi), %xmm6
        mulsd   16(%rdi), %xmm6
        movsd   0(%rsi), %xmm7
        mulsd   16(%rsi), %xmm7
        subsd   %xmm7, %xmm6
        mulsd   %xmm1, %xmm6
        addsd   16(%r8), %xmm6
        movsd   %xmm6, 16(%r8)

        # F[3] = F[3] + avisc*(aD*aVz - bD*bVz)
        movsd   0(%rdi), %xmm6
        mulsd   24(%rdi), %xmm6
        movsd   0(%rsi), %xmm7
        mulsd   24(%rsi), %xmm7
        subsd   %xmm7, %xmm6
        mulsd   %xmm1, %xmm6
        addsd   24(%r8), %xmm6
        movsd   %xmm6, 24(%r8)

        # F[4] = F[4] + avisc*(ea - eb)
        movapd  %xmm3, %xmm6
        subsd   %xmm5, %xmm6
        mulsd   %xmm1, %xmm6
        addsd   32(%r8), %xmm6
        movsd   %xmm6, 32(%r8)

        # ============ prevp = qp ============
.Lcopy_prev:
        xorq    %rax, %rax
.Lcopy_loop:
        movq    112(%rsp,%rax,8), %rcx
        movq    %rcx, (%rsp,%rax,8)
        incq    %rax
        cmpq    $7, %rax
        jl      .Lcopy_loop

        incq    %rbp
        cmpq    %r12, %rbp
        jle     .Lloop

        addq    $608, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   spark_faceflux, .-spark_faceflux

        .section .rodata
        .balign 16
.Labs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.Lzero:         .double 0.0
.Lone:          .double 1.0
.Ltwo:          .double 2.0
.Lthree:        .double 3.0
.Lfour:         .double 4.0
.Lhalf:         .double 0.5
.Lminus1:       .double -1.0
.Lzero25:       .double 0.25
.Lzero75:       .double 0.75
.Lzero85:       .double 0.85
.LoneM99:       .double 1e-99
.LoneM36:       .double 1e-36
.Lc1312:        .double 1.0833333333333333     # 13/12
.Lc01:          .double 0.1
.Lc03:          .double 0.3
.Lc06:          .double 0.6
.Lc26:          .double 0.3333333333333333     # 2/6
.Lcm76:         .double -1.1666666666666667   # -7/6
.Lc116:         .double 1.8333333333333333    # 11/6
.Lcm16:         .double -0.16666666666666666  # -1/6
.Lc56:          .double 0.8333333333333334    # 5/6

        .section .note.GNU-stack,"",@progbits
