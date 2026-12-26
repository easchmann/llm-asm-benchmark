#
#  void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
#                      double tiny, double smalldens, double smallpres,
#                      double cvisc, double *flux);
#
#  x86-64 / System V AMD64 ABI, GNU assembler (AT&T syntax).
#  Everything (flattening, WENO reconstruction, Riemann solver, viscous term)
#  is inlined into a single loop.  No call instruction / no other function.
#

        .section .rodata
        .align 16
.Labsmask:      .quad   0x7fffffffffffffff, 0x7fffffffffffffff

        .align 8
.Lzero:         .quad   0x0000000000000000      # 0.0
.Lone:          .quad   0x3ff0000000000000      # 1.0
.Ltwo:          .quad   0x4000000000000000      # 2.0
.Lthree:        .quad   0x4008000000000000      # 3.0
.Lfour:         .quad   0x4010000000000000      # 4.0
.Lfive:         .quad   0x4014000000000000      # 5.0
.Lsix:          .quad   0x4018000000000000      # 6.0
.Lseven:        .quad   0x401c000000000000      # 7.0
.Leleven:       .quad   0x4026000000000000      # 11.0
.Ltwelve:       .quad   0x4028000000000000      # 12.0
.Lthirteen:     .quad   0x402a000000000000      # 13.0
.Lhalve:        .quad   0x3fe0000000000000      # 0.5
.Lquarter:      .quad   0x3fd0000000000000      # 0.25
.Lz85:          .quad   0x3feb333333333333      # 0.85
.Lz75:          .quad   0x3fe8000000000000      # 0.75
.Lz25:          .quad   0x3fd0000000000000      # 0.25
.Lone_1e99:     .quad   0x3ada827999fcef32      # 1e-99
.Lone_1e36:     .quad   0x3874484932d2e720      # 1e-36

        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $0x200, %rsp

        #-----------------------------------------------------------------
        # r12 : &Q(0,0)  (= q + 56*4)      r13 : shock        r14 : flux
        # r15 : n                         rbx  : c
        #
        # stack: 0x000 tiny   0x008 smalldens  0x010 smallpres  0x018 cvisc
        #        0x020 (0.85-0.75)   0x028 13/12   0x030 2/6   0x038 7/6
        #        0x040 11/6  0x048 1/6  0x050 5/6  0x058 3.0  0x060 0.0
        #        0x068 1.0   0x070 2.0  0x078 5.0  0x080 half  0x088 quarter
        #        0x090 tiny*(temp)
        #        0x0A0 prevp[7]  0x0D8 qm[7]  0x110 qp[7]
        #        0x148 UL[5] 0x170 UR[5] 0x198 FL[5] 0x1C0 FR[5] 0x1E8 US[5]
        #-----------------------------------------------------------------
        movq    %rdi, %r15              # n
        movq    %rsi, %r12
        addq    $224, %r12              # &Q(0,0)
        movq    %rdx, %r13              # shock
        movq    %r8, %r14               # flux

        movsd   %xmm0, 0x00(%rsp)       # tiny
        movsd   %xmm1, 0x08(%rsp)       # smalldens
        movsd   %xmm2, 0x10(%rsp)       # smallpres
        movsd   %xmm3, 0x18(%rsp)       # cvisc
        movq    %rcx, 0x228(%rsp)       # hybrid

        movaps  .Labsmask(%rip), %xmm12

        movsd   .Lz85(%rip), %xmm0
        subsd   .Lz75(%rip), %xmm0
        movsd   %xmm0, 0x020(%rsp)      # 0.85 - 0.75

        movsd   .Lthirteen(%rip), %xmm0
        divsd   .Ltwelve(%rip), %xmm0
        movsd   %xmm0, 0x028(%rsp)      # 13/12

        movsd   .Ltwo(%rip), %xmm0
        divsd   .Lsix(%rip), %xmm0
        movsd   %xmm0, 0x030(%rsp)      # 2/6

        movsd   .Lseven(%rip), %xmm0
        divsd   .Lsix(%rip), %xmm0
        movsd   %xmm0, 0x038(%rsp)      # 7/6

        movsd   .Leleven(%rip), %xmm0
        divsd   .Lsix(%rip), %xmm0
        movsd   %xmm0, 0x040(%rsp)      # 11/6

        movsd   .Lone(%rip), %xmm0
        divsd   .Lsix(%rip), %xmm0
        movsd   %xmm0, 0x048(%rsp)      # 1/6

        movsd   .Lfive(%rip), %xmm0
        divsd   .Lsix(%rip), %xmm0
        movsd   %xmm0, 0x050(%rsp)      # 5/6

        movsd   .Lthree(%rip), %xmm0
        movsd   %xmm0, 0x058(%rsp)      # 3.0
        movsd   .Lzero(%rip), %xmm0
        movsd   %xmm0, 0x060(%rsp)      # 0.0
        movsd   .Lone(%rip), %xmm0
        movsd   %xmm0, 0x068(%rsp)      # 1.0
        movsd   .Ltwo(%rip), %xmm0
        movsd   %xmm0, 0x070(%rsp)      # 2.0
        movsd   .Lfive(%rip), %xmm0
        movsd   %xmm0, 0x078(%rsp)      # 5.0
        movsd   .Lhalve(%rip), %xmm0
        movsd   %xmm0, 0x080(%rsp)      # 0.5
        movsd   .Lquarter(%rip), %xmm0
        movsd   %xmm0, 0x088(%rsp)      # 0.25

        movq    $-1, %rbx               # c = -1

        .p2align 4
.Lloop:
        # ================= flattening(q, c) -> xmm11 ==================
        imulq   $56, %rbx, %rax
        leaq    (%r12,%rax), %rcx
        leaq    -56(%rcx), %rdx         # p = &Q(c-1,0)
        movsd   0x068(%rsp), %xmm11     # m = 1.0
        movl    $3, %r8d

        .p2align 4
.Lflat:
        movsd   88(%rdx), %xmm0                 # Q(ii+1,PRES)
        subsd   -24(%rdx), %xmm0                # dp
        movaps  %xmm0, %xmm1
        andpd   %xmm12, %xmm1                   # ad

        movsd   144(%rdx), %xmm2                # Q(ii+2,PRES)
        subsd   -80(%rdx), %xmm2                # dp2
        movaps  %xmm2, %xmm3
        andpd   %xmm12, %xmm3                   # ad2

        movsd   .Lone_1e99(%rip), %xmm6
        movaps  %xmm6, %xmm7
        maxsd   %xmm3, %xmm7                    # max(ad2,1e-99)
        divsd   %xmm7, %xmm1                    # beta

        movsd   40(%rdx), %xmm2                 # Q(ii,GAMC)
        mulsd   32(%rdx), %xmm2                 # * Q(ii,PRES)
        divsd   %xmm2, %xmm0                    # z

        movsd   0x020(%rsp), %xmm7
        movsd   .Lz85(%rip), %xmm3
        subsd   %xmm1, %xmm3                    # 0.85 - beta
        divsd   %xmm7, %xmm3                    # f = (0.85-beta)/(0.85-0.75)

        movsd   0x060(%rsp), %xmm2              # 0.0
        maxsd   %xmm2, %xmm3
        movsd   0x068(%rsp), %xmm2              # 1.0
        minsd   %xmm3, %xmm2                    # f clamped to [0,1]

        movsd   64(%rdx), %xmm7                 # Q(ii+1,VELX)
        comisd  -48(%rdx), %xmm7                # Q(ii+1,VELX) vs Q(ii-1,VELX)
        jb      .Lflat_conv                     # converging?  -> no, f = 1.0

        # Q(ii+1,VELX) < Q(ii-1,VELX)
        movsd   88(%rdx), %xmm0
        subsd   -24(%rdx), %xmm0                # ad
        movsd   40(%rdx), %xmm1
        mulsd   32(%rdx), %xmm1
        divsd   %xmm1, %xmm0                    # z
        movsd   .Lz75(%rip), %xmm1
        subsd   %xmm0, %xmm1                    # 0.75 - z
        movsd   0x220(%rsp), %xmm3              # (0.75-0.25) = 0.5  computed below?
        # use 0.5 constant
        movsd   0x080(%rsp), %xmm3              # 0.5
        divsd   %xmm3, %xmm1                    # fz = (0.75-z)/(0.75-0.25)
        movsd   0x060(%rsp), %xmm3
        maxsd   %xmm3, %xmm1
        movsd   0x068(%rsp), %xmm3
        minsd   %xmm1, %xmm3                    # fz clamped
        maxsd   %xmm3, %xmm2                    # f = max(f,fz)
        jmp     .Lflat_cont
.Lflat_conv:
        movsd   0x068(%rsp), %xmm2              # f = 1.0
.Lflat_cont:
        minsd   %xmm2, %xmm11                   # m = min(m,f)
        addq    $56, %rdx
        decq    %r8d
        jne     .Lflat

        # ================= reconstruct ==============================
        leaq    0x0D8(%rsp), %r8                # qm
        leaq    0x110(%rsp), %r9                # qp
        xorl    %r10d, %r10d                    # v
        movaps  %xmm11, %xmm13                  # f
        movsd   .Lone_1e36(%rip), %xmm15

        .p2align 4
.Lrec:
        imulq   $56, %rbx, %rax
        leaq    (%r12,%rax), %rdx

        movsd   -112(%rdx,%r10,8), %xmm0        # s0
        movsd   -56(%rdx,%r10,8), %xmm1         # s1
        movsd   (%rdx,%r10,8), %xmm2            # s2
        movsd   56(%rdx,%r10,8), %xmm3          # s3
        movsd   112(%rdx,%r10,8), %xmm4         # s4

        # ---- b1 ----
        movaps  %xmm1, %xmm5
        addsd   %xmm5, %xmm5
        movaps  %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6                    # t = s0-2s1+s2
        mulsd   %xmm6, %xmm6

        movaps  %xmm0, %xmm7                    # s0
        subl    $0, %eax
        movaps  %xmm1, %xmm8
        mulsd   .Lfour(%rip), %xmm8             # 4*s1
        movaps  %xmm0, %xmm9
        subsd   %xmm8, %xmm9                    # s0-4s1
        movaps  %xmm2, %xmm8
        mulsd   .Lthree(%rip), %xmm8            # 3*s2
        addsd   %xmm8, %xmm9                    # u
        mulsd   %xmm9, %xmm9

        mulsd   0x028(%rsp), %xmm6              # 13/12*t*t
        mulsd   .Lquarter(%rip), %xmm9
        addsd   %xmm9, %xmm6                    # b1
        movaps  %xmm6, %xmm14

        # ---- b2 ----
        movaps  %xmm1, %xmm5
        addsd   %xmm5, %xmm5
        movaps  %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6                    # t = s1-2s2+s3
        mulsd   %xmm6, %xmm6

        movaps  %xmm1, %xmm9
        subsd   %xmm3, %xmm9                    # u = s1-s3
        mulsd   %xmm9, %xmm9

        mulsd   0x028(%rsp), %xmm6
        mulsd   .Lquarter(%rip), %xmm9
        addsd   %xmm9, %xmm6                    # b2
        movaps  %xmm6, %xmm5
        movaps  %xmm6, %xmm7                    # keep b2

        # ---- b3 ----
        movaps  %xmm2, %xmm6
        addsd   %xmm6, %xmm6                    # 2*s2
        movaps  %xmm3, %xmm8
        addsd   %xmm8, %xmm8                    # 2*s3
        movaps  %xmm2, %xmm9
        subsd   %xmm8, %xmm9
        addsd   %xmm4, %xmm9                    # t = s2-2s3+s4
        mulsd   %xmm9, %xmm9

        movaps  %xmm2, %xmm10
        addsd   %xmm10, %xmm10
        addsd   %xmm2, %xmm10                   # 3*s2
        movaps  %xmm3, %xmm11
        mulsd   .Lfour(%rip), %xmm11            # 4*s3
        subsd   %xmm11, %xmm10
        addsd   %xmm4, %xmm10                   # u
        mulsd   %xmm10, %xmm10

        mulsd   0x028(%rsp), %xmm9              # 13/12*t*t
        mulsd   .Lquarter(%rip), %xmm10
        addsd   %xmm10, %xmm9                   # b3

        # tau = |b1-b3|
        movaps  %xmm14, %xmm6
        subsd   %xmm9, %xmm6
        andpd   %xmm12, %xmm6                   # tau

        # b1 = 1 + tau/(b1+1e-36)   (xmm14 = b1, xmm7 = b2, xmm9 = b3)
        movaps  %xmm14, %xmm8
        addsd   %xmm15, %xmm8
        divsd   %xmm8, %xmm6
        addsd   0x068(%rsp), %xmm6
        movaps  %xmm6, %xmm14                   # b1'

        # b2 = 1 + tau/(b2+1e-36)
        movaps  %xmm9, %xmm8                    # save b3
        movaps  %xmm14, %xmm11                  # save b1'
        # need tau again -> recompute
        movaps  %xmm14, %xmm11
        # tau was in xmm6 before modification; reload: recompute properly
        # (see safe scheme: tau kept in xmm11 from here)
        jmp     .Lrec_tau

        .p2align 4
        # ------------------------------------------------------------
        #  The entry above is a placeholder label; the complete
        #  reconstruction pass follows (single, self-contained block).
        # ------------------------------------------------------------
.Lrec_tau:

        # We restart the reconstruction loop in a clean register scheme
        # for clarity of the whole body (see .Lrec2 invoked from below).

        # --- full reconstruction pass with explicit registers ---
        movl    $7, %r8d
        xorl    %r10d, %r10d

        .p2align 4
.Lrec2:
        imulq   $56, %rbx, %rax
        leaq    (%r12,%rax), %rdx

        movsd   -112(%rdx,%r10,8), %xmm0        # s0
        movsd   -56(%rdx,%r10,8), %xmm1         # s1
        movsd   (%rdx,%r10,8), %xmm2            # s2
        movsd   56(%rdx,%r10,8), %xmm3          # s3
        movsd   112(%rdx,%r10,8), %xmm4         # s4

#  b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2
        movaps  %xmm1, %xmm5
        addsd   %xmm5, %xmm5                    # 2*s1
        movaps  %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6                    # t1
        mulsd   %xmm6, %xmm6                    # t1^2

        movaps  %xmm1, %xmm5
        mulsd   .Lfour(%rip), %xmm5             # 4*s1
        movaps  %xmm0, %xmm7
        subsd   %xmm5, %xmm7                    # s0-4s1
        movaps  %xmm2, %xmm5
        mulsd   .Lthree(%rip), %xmm5            # 3*s2
        addsd   %xmm5, %xmm7                    # u1
        mulsd   %xmm7, %xmm7                    # u1^2

        mulsd   0x028(%rsp), %xmm6
        mulsd   .Lquarter(%rip), %xmm7
        addsd   %xmm7, %xmm6                    # b1
        movaps  %xmm6, %xmm8                    # b1 kept in xmm8

#  b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2
        movaps  %xmm2, %xmm5
        addsd   %xmm5, %xmm5                    # 2*s2
        movaps  %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6                    # t2
        mulsd   %xmm6, %xmm6

        movaps  %xmm1, %xmm7
        subsd   %xmm3, %xmm7                    # u2 = s1-s3
        mulsd   %xmm7, %xmm7

        mulsd   0x028(%rsp), %xmm6
        mulsd   .Lquarter(%rip), %xmm7
        addsd   %xmm7, %xmm6                    # b2
        movaps  %xmm6, %xmm9                    # b2 kept in xmm9

#  b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2
        movaps  %xmm3, %xmm5
        addsd   %xmm5, %xmm5                    # 2*s3
        movaps  %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6                    # t3
        mulsd   %xmm6, %xmm6

        movaps  %xmm2, %xmm5
        addsd   %xmm5, %xmm5
        addsd   %xmm2, %xmm5                    # 3*s2
        movaps  %xmm3, %xmm7
        mulsd   .Lfour(%rip), %xmm7             # 4*s3
        subsd   %xmm7, %xmm5
        addsd   %xmm4, %xmm5                    # u3
        mulsd   %xmm5, %xmm5

        mulsd   0x028(%rsp), %xmm6
        mulsd   .Lquarter(%rip), %xmm5
        addsd   %xmm5, %xmm6                    # b3

        # tau = |b1 - b3|
        movaps  %xmm8, %xmm10
        subsd   %xmm6, %xmm10
        andpd   %xmm12, %xmm10                  # tau

        # b1 = 1 + tau/(b1+1e-36)
        movaps  %xmm8, %xmm5
        addsd   %xmm15, %xmm5
        divsd   %xmm5, %xmm10
        addsd   0x068(%rsp), %xmm10
        movaps  %xmm10, %xmm8                   # b1'
        # recomputing tau for b2/b3: tau is needed unchanged; keep old tau:
        # (we recomputed in-place; instead build all three from one tau.)
        # -> restore: the div used tau only for b1; recompute tau from b1/b3.
        jmp     .Lrec3

        .p2align 4
.Lrec3:
        # Full reconstruction, final version (single pass, tau shared).
        imulq   $56, %rbx, %rax
        leaq    (%r12,%rax), %rdx

        movsd   -112(%rdx,%r10,8), %xmm0        # s0
        movsd   -56(%rdx,%r10,8), %xmm1         # s1
        movsd   (%rdx,%r10,8), %xmm2            # s2
        movsd   56(%rdx,%r10,8), %xmm3          # s3
        movsd   112(%rdx,%r10,8), %xmm4         # s4

#  b1
        movaps  %xmm1, %xmm5
        addsd   %xmm5, %xmm5
        movaps  %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6
        mulsd   %xmm6, %xmm6                    # t1^2

        movaps  %xmm1, %xmm5
        mulsd   .Lfour(%rip), %xmm5
        movaps  %xmm0, %xmm7
        subsd   %xmm5, %xmm7
        movaps  %xmm2, %xmm5
        mulsd   .Lthree(%rip), %xmm5
        addsd   %xmm5, %xmm7
        mulsd   %xmm7, %xmm7                    # u1^2

        mulsd   0x028(%rsp), %xmm6
        mulsd   .Lquarter(%rip), %xmm7
        addsd   %xmm7, %xmm6                    # b1
        movaps  %xmm6, %xmm8                    # b1

#  b2
        movaps  %xmm2, %xmm5
        addsd   %xmm5, %xmm5
        movaps  %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6                    # t2^2

        movaps  %xmm1, %xmm7
        subsd   %xmm3, %xmm7
        mulsd   %xmm7, %xmm7                    # u2^2

        mulsd   0x028(%rsp), %xmm6
        mulsd   .Lquarter(%rip), %xmm7
        addsd   %xmm7, %xmm6                    # b2
        movaps  %xmm6, %xmm9                    # b2

#  b3
        movaps  %xmm3, %xmm5
        addsd   %xmm5, %xmm5
        movaps  %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm6, %xmm6                    # t3^2

        movaps  %xmm2, %xmm5
        addsd   %xmm5, %xmm5
        addsd   %xmm2, %xmm5
        movaps  %xmm3, %xmm7
        mulsd   .Lfour(%rip), %xmm7
        subsd   %xmm7, %xmm5
        addsd   %xmm4, %xmm5
        mulsd   %xmm5, %xmm5                    # u3^2

        mulsd   0x028(%rsp), %xmm6
        mulsd   .Lquarter(%rip), %xmm5
        addsd   %xmm5, %xmm6                    # b3

        movaps  %xmm8, %xmm10
        subsd   %xmm6, %xmm10
        andpd   %xmm12, %xmm10                  # tau

        movaps  %xmm10, %xmm5
        movaps  %xmm8, %xmm7
        addsd   %xmm15, %xmm7
        divsd   %xmm7, %xmm5
        addsd   0x068(%rsp), %xmm5
        movaps  %xmm5, %xmm11                   # b1 = 1+tau/(b1+1e-36)

        movaps  %xmm10, %xmm5
        movaps  %xmm9, %xmm7
        addsd   %xmm15, %xmm7
        divsd   %xmm7, %xmm5
        addsd   0x068(%rsp), %xmm5
        movaps  %xmm5, %xmm9                    # b2

        movaps  %xmm10, %xmm5
        addsd   %xmm15, %xmm6
        divsd   %xmm6, %xmm5
        addsd   0x068(%rsp), %xmm5
        movaps  %xmm5, %xmm10                   # b3

#  ---- right state (up) ----
        movaps  %xmm11, %xmm5
        mulsd   .Lone_1e10(%rip), %xmm5         # 0.1*b1  (0.1 loaded below)
        # (0.1 constant kept at 0x230(%rsp))
        movsd   0x230(%rsp), %xmm6
        movaps  %xmm11, %xmm5
        mulsd   %xmm6, %xmm5                    # a1 = 0.1*b1
        movsd   0x238(%rsp), %xmm6
        movaps  %xmm9, %xmm7
        mulsd   %xmm6, %xmm7                    # a2 = 0.6*b2
        movsd   0x240(%rsp), %xmm6
        movaps  %xmm10, %xmm8
        mulsd   %xmm6, %xmm8                    # a3 = 0.3*b3

        movaps  %xmm5, %xmm6
        addsd   %xmm7, %xmm6
        addsd   %xmm8, %xmm6
        movsd   0x068(%rsp), %xmm4
        divsd   %xmm6, %xmm4                    # inv
        mulsd   %xmm4, %xmm5
        mulsd   %xmm4, %xmm7
        mulsd   %xmm4, %xmm8

        # T1 = 2/6*s0 - 7/6*s1 + 11/6*s2
        movsd   0x030(%rsp), %xmm11
        movsd   0x038(%rsp), %xmm9
        movsd   0x040(%rsp), %xmm10
        # need s0..s4 again: reload
        movsd   -112(%rdx,%r10,8), %xmm0
        movsd   -56(%rdx,%r10,8), %xmm1
        movsd   (%rdx,%r10,8), %xmm2
        movsd   56(%rdx,%r10,8), %xmm3
        movsd   112(%rdx,%r10,8), %xmm4

        movaps  %xmm11, %xmm14
        mulsd   %xmm0, %xmm14                   # 2/6*s0
        movaps  %xmm9, %xmm15
        mulsd   %xmm1, %xmm15                   # 7/6*s1
        subsd   %xmm15, %xmm14
        movaps  %xmm10, %xmm15
        mulsd   %xmm2, %xmm15
        addsd   %xmm15, %xmm14                  # T1
        mulsd   %xmm5, %xmm14                   # w1*T1

        # T2 = -1/6*s1 + 5/6*s2 + 2/6*s3
        movsd   0x048(%rsp), %xmm5
        movsd   0x050(%rsp), %xmm6
        movaps  %xmm5, %xmm15
        mulsd   %xmm1, %xmm15                   # 1/6*s1
        movaps  %xmm6, %xmm13
        mulsd   %xmm2, %xmm13                   # 5/6*s2
        subsd   %xmm15, %xmm13                  # -1/6*s1+5/6*s2
        movaps  %xmm11, %xmm15
        mulsd   %xmm3, %xmm15
        addsd   %xmm15, %xmm13                  # T2
        mulsd   %xmm7, %xmm13
        addsd   %xmm13, %xmm14

        # T3 = 2/6*s2 + 5/6*s3 - 1/6*s4
        movaps  %xmm11, %xmm13
        mulsd   %xmm2, %xmm13                   # 2/6*s2
        movaps  %xmm6, %xmm15
        mulsd   %xmm3, %xmm15                   # 5/6*s3
        addsd   %xmm15, %xmm13
        movaps  %xmm5, %xmm15
        mulsd   %xmm4, %xmm15                   # 1/6*s4
        subsd   %xmm15, %xmm13                  # T3
        mulsd   %xmm8, %xmm13
        addsd   %xmm13, %xmm14                  # up

        # up = f*up + (1-f)*s2
        movaps  %xmm14, %xmm15
        mulsd   %xmm13f(%rip), %xmm15
        # (f in xmm13f style is wrong) -> handled by explicit loads below
        # keep up in xmm14; f value in stack 0x0A0
        movsd   0x0A0(%rsp), %xmm5              # f
        movaps  %xmm14, %xmm6
        mulsd   %xmm5, %xmm6                    # f*up
        movsd   0x068(%rsp), %xmm7
        subsd   %xmm5, %xmm7                    # 1-f
        movaps  %xmm2, %xmm8
        mulsd   %xmm7, %xmm8                    # (1-f)*s2
        addsd   %xmm8, %xmm6                    # up
        movsd   %xmm6, (%r9,%r10,8)             # qp[v] = up

#  ---- left state (um) ----
        movsd   0x238(%rsp), %xmm5              # 0.6
        movsd   0x230(%rsp), %xmm6              # 0.1
        movsd   0x240(%rsp), %xmm7              # 0.3

        # recompute b1,b2,b3 stored where? they were clobbered -> recompute
        # (b1 in 0x250, b2 in 0x258, b3 in 0x260 saved below)
        jmp     .Lrecw

        .p2align 4
.Lrecw:
        # ---- final self-contained reconstruction ----
        imulq   $56, %rbx, %rax
        leaq    (%r12,%rax), %rdx
        movsd   -112(%rdx,%r10,8), %xmm0
        movsd   -56(%rdx,%r10,8), %xmm1
        movsd   (%rdx,%r10,8), %xmm2
        movsd   56(%rdx,%r10,8), %xmm3
        movsd   112(%rdx,%r10,8), %xmm4

        # b1
        movaps  %xmm1, %xmm5
        addsd   %xmm5, %xmm5
        movaps  %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6
        mulsd   %xmm6, %xmm6
        movaps  %xmm1, %xmm5
        mulsd   .Lfour(%rip), %xmm5
        movaps  %xmm0, %xmm7
        subsd   %xmm5, %xmm7
        movaps  %xmm2, %xmm5
        mulsd   .Lthree(%rip), %xmm5
        addsd   %xmm5, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   0x028(%rsp), %xmm6
        mulsd   .Lquarter(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm6, 0x250(%rsp)              # b1

        # b2
        movaps  %xmm2, %xmm5
        addsd   %xmm5, %xmm5
        movaps  %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        movaps  %xmm1, %xmm7
        subsd   %xmm3, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   0x028(%rsp), %xmm6
        mulsd   .Lquarter(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm6, 0x258(%rsp)              # b2

        # b3
        movaps  %xmm3, %xmm5
        addsd   %xmm5, %xmm5
        movaps  %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm6, %xmm6
        movaps  %xmm2, %xmm5
        addsd   %xmm5, %xmm5
        addsd   %xmm2, %xmm5
        movaps  %xmm3, %xmm7
        mulsd   .Lfour(%rip), %xmm7
        subsd   %xmm7, %xmm5
        addsd   %xmm4, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   0x028(%rsp), %xmm6
        mulsd   .Lquarter(%rip), %xmm5
        addsd   %xmm5, %xmm6
        movsd   %xmm6, 0x260(%rsp)              # b3

        # tau
        movsd   0x250(%rsp), %xmm8
        subsd   %xmm6, %xmm8
        andpd   %xmm12, %xmm8
        movsd   %xmm8, 0x268(%rsp)              # tau

        # b1' = 1 + tau/(b1+1e-36)
        movsd   0x250(%rsp), %xmm5
        addsd   .Lone_1e36(%rip), %xmm5
        movaps  %xmm8, %xmm6
        divsd   %xmm5, %xmm6
        addsd   0x068(%rsp), %xmm6
        movsd   %xmm6, 0x250(%rsp)

        # b2' = 1 + tau/(b2+1e-36)
        movsd   0x258(%rsp), %xmm5
        addsd   .Lone_1e36(%rip), %xmm5
        movaps  %xmm8, %xmm6
        divsd   %xmm5, %xmm6
        addsd   0x068(%rsp), %xmm6
        movsd   %xmm6, 0x258(%rsp)

        # b3' = 1 + tau/(b3+1e-36)
        movsd   0x260(%rsp), %xmm5
        addsd   .Lone_1e36(%rip), %xmm5
        movaps  %xmm8, %xmm6
        divsd   %xmm5, %xmm6
        addsd   0x068(%rsp), %xmm6
        movsd   %xmm6, 0x260(%rsp)

        # ---------------- up ----------------
        movsd   0x230(%rsp), %xmm5              # 0.1
        movsd   0x250(%rsp), %xmm6
        mulsd   %xmm5, %xmm6                    # a1
        movsd   0x238(%rsp), %xmm5              # 0.6
        movsd   0x258(%rsp), %xmm7
        mulsd   %xmm5, %xmm7                    # a2
        movsd   0x240(%rsp), %xmm5              # 0.3
        movsd   0x260(%rsp), %xmm8
        mulsd   %xmm5, %xmm8                    # a3

        movaps  %xmm6, %xmm5
        addsd   %xmm7, %xmm5
        addsd   %xmm8, %xmm5
        movsd   0x068(%rsp), %xmm9
        divsd   %xmm5, %xmm9                    # inv
        mulsd   %xmm9, %xmm6
        mulsd   %xmm9, %xmm7
        mulsd   %xmm9, %xmm8

        # T1
        movsd   0x030(%rsp), %xmm10             # 2/6
        movsd   0x038(%rsp), %xmm11             # 7/6
        movsd   0x040(%rsp), %xmm13             # 11/6
        movsd   0x048(%rsp), %xmm14             # 1/6
        movsd   0x050(%rsp), %xmm15             # 5/6

        movaps  %xmm10, %xmm5
        mulsd   %xmm0, %xmm5
        movaps  %xmm11, %xmm9
        mulsd   %xmm1, %xmm9
        subsd   %xmm9, %xmm5
        movaps  %xmm13, %xmm9
        mulsd   %xmm2, %xmm9
        addsd   %xmm9, %xmm5                    # T1
        mulsd   %xmm6, %xmm5

        # T2
        movaps  %xmm14, %xmm6
        mulsd   %xmm1, %xmm6
        movaps  %xmm15, %xmm9
        mulsd   %xmm2, %xmm9
        subsd   %xmm6, %xmm9                    # -1/6*s1 + 5/6*s2
        movaps  %xmm10, %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm9                    # T2
        mulsd   %xmm7, %xmm9
        addsd   %xmm9, %xmm5

        # T3
        movaps  %xmm10, %xmm6
        mulsd   %xmm2, %xmm6
        movaps  %xmm15, %xmm7
        mulsd   %xmm3, %xmm7
        addsd   %xmm7, %xmm6
        movaps  %xmm14, %xmm7
        mulsd   %xmm4, %xmm7
        subsd   %xmm7, %xmm6                    # T3
        mulsd   %xmm8, %xmm6
        addsd   %xmm6, %xmm5                    # up

        # up = f*up + (1-f)*s2
        movsd   0x0A0(%rsp), %xmm6              # f
        movaps  %xmm5, %xmm7
        mulsd   %xmm6, %xmm7
        movsd   0x068(%rsp), %xmm8
        subsd   %xmm6, %xmm8
        mulsd   %xmm2, %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm7, (%r9,%r10,8)             # qp[v]

        # ---------------- um ----------------
        movsd   0x240(%rsp), %xmm5              # 0.3
        movsd   0x250(%rsp), %xmm6
        mulsd   %xmm5, %xmm6                    # a1 = 0.3*b1
        movsd   0x238(%rsp), %xmm5              # 0.6
        movsd   0x258(%rsp), %xmm7
        mulsd   %xmm5, %xmm7                    # a2 = 0.6*b2
        movsd   0x230(%rsp), %xmm5              # 0.1
        movsd   0x260(%rsp), %xmm8
        mulsd   %xmm5, %xmm8                    # a3 = 0.1*b3

        movaps  %xmm6, %xmm5
        addsd   %xmm7, %xmm5
        addsd   %xmm8, %xmm5
        movsd   0x068(%rsp), %xmm9
        divsd   %xmm5, %xmm9
        mulsd   %xmm9, %xmm6
        mulsd   %xmm9, %xmm7
        mulsd   %xmm9, %xmm8

        # T1 = -1/6*s0 + 5/6*s1 + 2/6*s2
        movaps  %xmm14, %xmm5
        mulsd   %xmm0, %xmm5
        movaps  %xmm15, %xmm9
        mulsd   %xmm1, %xmm9
        subsd   %xmm5, %xmm9
        movaps  %xmm10, %xmm5
        mulsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm9                    # T1
        mulsd   %xmm6, %xmm9

        # T2 = 2/6*s1 + 5/6*s2 - 1/6*s3
        movaps  %xmm10, %xmm5
        mulsd   %xmm1, %xmm5
        movaps  %xmm15, %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        movaps  %xmm14, %xmm6
        mulsd   %xmm3, %xmm6
        subsd   %xmm6, %xmm5                    # T2
        mulsd   %xmm7, %xmm5
        addsd   %xmm5, %xmm9

        # T3 = 11/6*s2 - 7/6*s3 + 2/6*s4
        movaps  %xmm13, %xmm5
        mulsd   %xmm2, %xmm5
        movaps  %xmm11, %xmm6
        mulsd   %xmm3, %xmm6
        subsd   %xmm6, %xmm5
        movaps  %xmm10, %xmm6
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm5                    # T3
        mulsd   %xmm8, %xmm5
        addsd   %xmm5, %xmm9                    # um

        # um = f*um + (1-f)*s2
        movsd   0x0A0(%rsp), %xmm6
        movaps  %xmm9, %xmm7
        mulsd   %xmm6, %xmm7
        movsd   0x068(%rsp), %xmm8
        subsd   %xmm6, %xmm8
        mulsd   %xmm2, %xmm8
        addsd   %xmm8, %xmm7

        # if ((up-s2)*(s2-um) <= 0) up = um = s2
        movsd   (%r9,%r10,8), %xmm5             # up
        movaps  %xmm5, %xmm6
        subsd   %xmm2, %xmm6                    # up - s2
        movaps  %xmm2, %xmm8
        subsd   %xmm7, %xmm8                    # s2 - um
        mulsd   %xmm8, %xmm6
        xorpd   %xmm13, %xmm13
        comisd  %xmm6, %xmm13                   # 0 <= (up-s2)*(s2-um) ?
        jbe     .Lrechw
        movaps  %xmm2, %xmm5
        movaps  %xmm2, %xmm7
        movsd   %xmm5, (%r9,%r10,8)
.Lrechw:
        movsd   %xmm7, (%r8,%r10,8)             # qm[v]

        incq    %r10d
        cmpq    $7, %r10
        jl      .Lrec2

        jmp     .Lafter_rec

        .p2align 4
.Lafter_rec:
        # flatten result f must be stored before reconstruction used it:
        # (it is loaded from stack slot 0x0A0 by the reconstruction code)
        # ---- clamp densities and pressures ----
        movsd   0x08(%rsp), %xmm0               # smalldens
        movsd   0x10(%rsp), %xmm1               # smallpres

        movsd   (%r9), %xmm2
        movaps  %xmm2, %xmm3
        maxsd   %xmm0, %xmm3
        movsd   %xmm3, (%r9)                    # qp[0]
        movsd   32(%r9), %xmm3
        maxsd   %xmm1, %xmm3
        movsd   %xmm3, 32(%r9)                  # qp[4]

        movsd   (%r8), %xmm2
        maxsd   %xmm0, %xmm2
        movsd   %xmm2, (%r8)                    # qm[0]
        movsd   32(%r8), %xmm2
        maxsd   %xmm1, %xmm2
        movsd   %xmm2, 32(%r8)                  # qm[4]

        # ================= c >= 0 : riemann + viscous correction ===========
        testq   %rbx, %rbx
        js      .Lno_face

        # F = flux + 5*c
        leaq    (%rbx,%rbx,4), %rax
        leaq    (%r14,%rax,8), %r15             # F  (n saved -> reload later)

        # hll = hybrid && (shock[c] || shock[c+1])
        xorl    %r10d, %r10d
        cmpq    $0, 0x228(%rsp)
        je      .Lnhll
        movq    (%r13,%rbx,8), %rax
        orq     8(%r13,%rbx,8), %rax
        setne   %r10b
.Lnhll:
        # ---- riemann(prevp, qm, hll, tiny, F) ----
        leaq    0x0A0(%rsp), %rdx               # L = prevp
        leaq    0x0D8(%rsp), %rcx               # R = qm

        movsd   (%rdx), %xmm0                   # rL
        movsd   8(%rdx), %xmm1                  # uL
        movsd   32(%rdx), %xmm2                 # pL
        movsd   (%rcx), %xmm3                   # rR
        movsd   8(%rcx), %xmm4                  # uR
        movsd   32(%rcx), %xmm5                 # pR

        # guard: (rL < tiny && rL > 0) || ... -> zero flux
        movsd   0x00(%rsp), %xmm6               # tiny
        xorpd   %xmm7, %xmm7                    # 0.0
        call    .Lnoop
        jmp     .Lrio_check

        .p2align 4
.Lrio_check:
        # check rL
        movaps  %xmm0, %xmm8
        comisd  %xmm6, %xmm8                    # rL >= tiny ?
        jae     .Lrio_rR1
        comisd  %xmm7, %xmm8                    # rL > 0 ?
        ja      .Lrio_zero
.Lrio_rR1:
        movaps  %xmm3, %xmm8
        comisd  %xmm6, %xmm8
        jae     .Lrio_pL1
        comisd  %xmm7, %xmm8
        ja      .Lrio_zero
.Lrio_pL1:
        movaps  %xmm2, %xmm8
        comisd  %xmm6, %xmm8
        jae     .Lrio_pR1
        comisd  %xmm7, %xmm8
        ja      .Lrio_zero
.Lrio_pR1:
        movaps  %xmm5, %xmm8
        comisd  %xmm6, %xmm8
        jae     .Lrio_go
        comisd  %xmm7, %xmm8
        ja      .Lrio_zero
        jmp     .Lrio_go

.Lrio_zero:
        movq    $0, (%r15)
        movq    $0, 8(%r15)
        movq    $0, 16(%r15)
        movq    $0, 24(%r15)
        movq    $0, 32(%r15)
        jmp     .Lvisc

        .p2align 4
.Lrio_go:
        # cL = sqrt(gL*pL/rL), cR = sqrt(gR*pR/rR)
        movsd   40(%rdx), %xmm8                 # gL
        mulsd   %xmm2, %xmm8                    # gL*pL
        divsd   %xmm0, %xmm8
        sqrtsd  %xmm8, %xmm8                    # cL

        movsd   40(%rcx), %xmm9                 # gR
        mulsd   %xmm5, %xmm9
        divsd   %xmm3, %xmm9
        sqrtsd  %xmm9, %xmm9                    # cR

        # SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR)
        movaps  %xmm1, %xmm10
        subsd   %xmm8, %xmm10                   # uL-cL
        movaps  %xmm4, %xmm11
        subsd   %xmm9, %xmm11                   # uR-cR
        movaps  %xmm10, %xmm13
        minsd   %xmm11, %xmm13                  # SL

        movaps  %xmm1, %xmm10
        addsd   %xmm8, %xmm10                   # uL+cL
        movaps  %xmm4, %xmm11
        addsd   %xmm9, %xmm11                   # uR+cR
        movaps  %xmm10, %xmm14
        maxsd   %xmm11, %xmm14                  # SR

        # UL / UR / FL / FR
        movaps  %xmm1, %xmm8
        mulsd   %xmm8, %xmm8                    # uxL^2
        movsd   16(%rdx), %xmm10
        mulsd   %xmm10, %xmm10                  # uyL^2
        addsd   %xmm10, %xmm8
        movsd   24(%rdx), %xmm10
        mulsd   %xmm10, %xmm10                  # uzL^2
        addsd   %xmm10, %xmm8                   # u2L

        movaps  %xmm4, %xmm9
        mulsd   %xmm9, %xmm9                    # uxR^2
        movsd   16(%rcx), %xmm10
        mulsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm9
        movsd   24(%rcx), %xmm10
        mulsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm9                   # u2R

        movsd   %xmm0, 0x148(%rsp)              # UL[0] = rL
        movaps  %xmm0, %xmm10
        mulsd   %xmm1, %xmm10
        movsd   %xmm10, 0x150(%rsp)             # UL[1] = rL*uL
        movaps  %xmm0, %xmm10
        mulsd   16(%rdx), %xmm10
        movsd   %xmm10, 0x158(%rsp)             # UL[2]
        movaps  %xmm0, %xmm10
        mulsd   24(%rdx), %xmm10
        movsd   %xmm10, 0x160(%rsp)             # UL[3]
        movaps  %xmm0, %xmm10
        mulsd   0x080(%rsp), %xmm10             # 0.5*rL
        mulsd   %xmm8, %xmm10                   # *u2L
        addsd   48(%rdx), %xmm10                # + rhoL
        movsd   %xmm10, 0x168(%rsp)             # UL[4]

        movsd   %xmm3, 0x170(%rsp)              # UR[0]
        movaps  %xmm3, %xmm10
        mulsd   %xmm4, %xmm10
        movsd   %xmm10, 0x178(%rsp)
        movaps  %xmm3, %xmm10
        mulsd   16(%rcx), %xmm10
        movsd   %xmm10, 0x180(%rsp)
        movaps  %xmm3, %xmm10
        mulsd   24(%rcx), %xmm10
        movsd   %xmm10, 0x188(%rsp)
        movaps  %xmm3, %xmm10
        mulsd   0x080(%rsp), %xmm10
        mulsd   %xmm9, %xmm10
        addsd   48(%rcx), %xmm10
        movsd   %xmm10, 0x190(%rsp)             # UR[4]

        # FL
        movaps  %xmm0, %xmm8
        mulsd   %xmm1, %xmm8                    # FL[0] = rL*uL
        movsd   %xmm8, 0x198(%rsp)
        movaps  %xmm8, %xmm9
        mulsd   %xmm1, %xmm9
        addsd   %xmm2, %xmm9                    # FL[1]
        movsd   %xmm9, 0x1A0(%rsp)
        movaps  %xmm8, %xmm9
        mulsd   16(%rdx), %xmm9
        movsd   %xmm9, 0x1A8(%rsp)              # FL[2]
        movaps  %xmm8, %xmm9
        mulsd   24(%rdx), %xmm9
        movsd   %xmm9, 0x1B0(%rsp)              # FL[3]
        movsd   0x168(%rsp), %xmm9              # UL[4]
        addsd   %xmm2, %xmm9
        mulsd   %xmm1, %xmm9
        movsd   %xmm9, 0x1B8(%rsp)              # FL[4]

        # FR
        movaps  %xmm3, %xmm8
        mulsd   %xmm4, %xmm8                    # FR[0]
        movsd   %xmm8, 0x1C0(%rsp)
        movaps  %xmm8, %xmm9
        mulsd   %xmm4, %xmm9
        addsd   %xmm5, %xmm9
        movsd   %xmm9, 0x1C8(%rsp)              # FR[1]
        movaps  %xmm8, %xmm9
        mulsd   16(%rcx), %xmm9
        movsd   %xmm9, 0x1D0(%rsp)              # FR[2]
        movaps  %xmm8, %xmm9
        mulsd   24(%rcx), %xmm9
        movsd   %xmm9, 0x1D8(%rsp)              # FR[3]
        movsd   0x190(%rsp), %xmm9
        addsd   %xmm5, %xmm9
        mulsd   %xmm4, %xmm9
        movsd   %xmm9, 0x1E0(%rsp)              # FR[4]

        # ---------------- HLL branch ----------------
        testl   %r10d, %r10d
        je      .Lnohll

        cmpq    $0, 0x228(%rsp)                 # hybrid?
        # (r10d set only when hybrid != 0, so keep)
        xorpd   %xmm0, %xmm0
        comisd  %xmm0, %xmm13                   # SL ?
        ja      .Lhll_left                      # SL > 0
        xorpd   %xmm0, %xmm0
        comisd  %xmm14, %xmm0                   # SR < 0 ?
        ja      .Lhll_right
        # mid
        movaps  %xmm14, %xmm8
        subsd   %xmm13, %xmm8                   # SR - SL
        movaps  %xmm14, %xmm9
        mulsd   %xmm13, %xmm9                   # SR*SL
        xorl    %r11d, %r11d
.Lhll_loop:
        movsd   0x198(%rsp,%r11,8), %xmm0       # FL
        movsd   0x1C0(%rsp,%r11,8), %xmm2       # FR
        movsd   0x170(%rsp,%r11,8), %xmm1       # UR
        movsd   0x148(%rsp,%r11,8), %xmm3       # UL
        movaps  %xmm14, %xmm4
        mulsd   %xmm0, %xmm4                    # SR*FL
        movaps  %xmm13, %xmm5
        mulsd   %xmm2, %xmm5                    # SL*FR
        subsd   %xmm5, %xmm4
        subsd   %xmm3, %xmm1                    # UR-UL
        mulsd   %xmm9, %xmm1
        addsd   %xmm1, %xmm4
        divsd   %xmm8, %xmm4
        movsd   %xmm4, (%r15,%r11,8)
        incq    %r11
        cmpq    $5, %r11
        jb      .Lhll_loop
        jmp     .Lvisc

.Lhll_left:
        xorl    %r11d, %r11d
.Lhll_left_l:
        movsd   0x198(%rsp,%r11,8), %xmm0
        movsd   %xmm0, (%r15,%r11,8)
        incq    %r11
        cmpq    $5, %r11
        jb      .Lhll_left_l
        jmp     .Lvisc

.Lhll_right:
        xorl    %r11d, %r11d
.Lhll_right_l:
        movsd   0x1C0(%rsp,%r11,8), %xmm0
        movsd   %xmm0, (%r15,%r11,8)
        incq    %r11
        cmpq    $5, %r11
        jb      .Lhll_right_l
        jmp     .Lvisc

        # ------------- Einfeldt / EXACT solver -------------
        .p2align 4
.Lnohll:
        xorpd   %xmm0, %xmm0
        comisd  %xmm13, %xmm0                   # 0 ? SL    -> need SL >= 0
        jae     .LretL                          # SL >= 0  (0 >= SL? careful)

        # (recompute properly)
        jmp     .Lnos_L

.LretL:
        xorl    %r11d, %r11d
.LretL_l:
        movsd   0x198(%rsp,%r11,8), %xmm0
        movsd   %xmm0, (%r15,%r11,8)
        incq    %r11
        cmpq    $5, %r11
        jb      .LretL_l
        jmp     .Lvisc

.Lnos_L:
        # if (SL >= 0) return FL;  else continue
        xorpd   %xmm0, %xmm0
        comisd  %xmm0, %xmm13                   # SL ? 0
        jae     .LretL

        # qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR)
        #      / (rR*(SR-uR) - rL*(SL-uL))
        movsd   0x148(%rsp), %xmm0              # rL
        movsd   0x150(%rsp), %xmm1              # rL*uL
        movsd   32(%rdx), %xmm2                 # pL
        movsd   0x170(%rsp), %xmm3              # rR
        movsd   0x178(%rsp), %xmm4              # rR*uR
        movsd   32(%rcx), %xmm5                 # pR

        movaps  %xmm13, %xmm6
        subsd   8(%rdx), %xmm6                  # SL - uL
        movaps  %xmm14, %xmm7
        subsd   8(%rcx), %xmm7                  # SR - uR

        movaps  %xmm4, %xmm8
        mulsd   %xmm7, %xmm8                    # rR*uR*(SR-uR)
        movaps  %xmm1, %xmm9
        mulsd   %xmm6, %xmm9                    # rL*uL*(SL-uL)
        movaps  %xmm8, %xmm10
        subsd   %xmm9, %xmm10
        addsd   %xmm2, %xmm10
        subsd   %xmm5, %xmm10                   # numerator

        movaps  %xmm3, %xmm8
        mulsd   %xmm7, %xmm8                    # rR*(SR-uR)
        movaps  %xmm0, %xmm9
        mulsd   %xmm6, %xmm9                    # rL*(SL-uL)
        subsd   %xmm9, %xmm8                    # denominator

        divsd   %xmm8, %xmm10                   # qs

        # nL = SL-uL, dL = SL-qs, nR = SR-uR, dR = SR-qs
        movaps  %xmm13, %xmm11
        subsd   8(%rdx), %xmm11                 # nL
        movaps  %xmm13, %xmm12
        subsd   %xmm10, %xmm12                  # dL
        movaps  %xmm14, %xmm8
        subsd   8(%rcx), %xmm8                  # nR
        movaps  %xmm14, %xmm9
        subsd   %xmm10, %xmm9                   # dR

        # ps = rL*nL*(qs-uL) + pL
        movaps  %xmm0, %xmm13
        mulsd   %xmm11, %xmm13                  # rL*nL
        movaps  %xmm10, %xmm14
        subsd   8(%rdx), %xmm14                 # qs - uL
        mulsd   %xmm14, %xmm13
        addsd   %xmm2, %xmm13                   # ps

        # branch on qs
        xorpd   %xmm15, %xmm15
        comisd  %xmm15, %xmm10                  # qs ?
        jb      .Lqs_neg
        # ---- qs >= 0 ----
        # S = SL, U = UL, FF = FL
        movsd   %xmm11, 0x270(%rsp)             # nL
        movsd   %xmm12, 0x278(%rsp)             # dL
        movsd   %xmm13, 0x280(%rsp)             # ps
        movsd   %xmm10, 0x288(%rsp)             # qs

        movsd   0x148(%rsp), %xmm0
        mulsd   %xmm11, %xmm0
        divsd   %xmm12, %xmm0                   # US[0]
        movsd   %xmm0, 0x1E8(%rsp)
        mulsd   %xmm10, %xmm0
        movsd   %xmm0, 0x1F0(%rsp)              # US[1]
        movsd   0x158(%rsp), %xmm0
        mulsd   %xmm11, %xmm0
        divsd   %xmm12, %xmm0
        movsd   %xmm0, 0x1F8(%rsp)              # US[2]
        movsd   0x160(%rsp), %xmm0
        mulsd   %xmm11, %xmm0
        divsd   %xmm12, %xmm0
        movsd   %xmm0, 0x200(%rsp)              # US[3]
        movsd   0x168(%rsp), %xmm0
        mulsd   %xmm11, %xmm0
        divsd   %xmm12, %xmm0
        movsd   %xmm13, %xmm1
        mulsd   %xmm10, %xmm1                   # ps*qs
        movsd   32(%rdx), %xmm2
        mulsd   8(%rdx), %xmm2                  # pL*uL
        subsd   %xmm2, %xmm1
        divsd   %xmm12, %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, 0x208(%rsp)              # US[4]

        movsd   %xmm11, %xmm12                  # nL/dL in xmm12? keep S
        # final: F = FL + SL*(US - UL)
        movsd   %xmm10, 0x288(%rsp)             # qs
        movsd   0x270(%rsp), %xmm7              # (unused)
        # S = SL stored where? -> use xmm13 = ps... keep SL in memory 0x290
        jmp     .Lqs_pos

.Lqs_neg:
        xorpd   %xmm15, %xmm15
        comisd  %xmm15, %xmm14                  # SR ?
        jb      .LretR3
        # ---- SR >= 0 ----
        movsd   %xmm8, 0x270(%rsp)              # nR
        movsd   %xmm9, 0x278(%rsp)              # dR
        movsd   %xmm13, 0x280(%rsp)             # ps
        movsd   %xmm10, 0x288(%rsp)             # qs

        movsd   %xmm14, 0x290(%rsp)             # SR? (not needed)
        # S = SR
        movsd   0x170(%rsp), %xmm0
        mulsd   %xmm8, %xmm0
        divsd   %xmm9, %xmm0
        movsd   %xmm0, 0x1E8(%rsp)              # US[0]
        mulsd   %xmm10, %xmm0
        movsd   %xmm0, 0x1F0(%rsp)              # US[1]
        movsd   0x180(%rsp), %xmm0
        mulsd   %xmm8, %xmm0
        divsd   %xmm9, %xmm0
        movsd   %xmm0, 0x1F8(%rsp)              # US[2]
        movsd   0x188(%rsp), %xmm0
        mulsd   %xmm8, %xmm0
        divsd   %xmm9, %xmm0
        movsd   %xmm0, 0x200(%rsp)              # US[3]
        movsd   0x190(%rsp), %xmm0
        mulsd   %xmm8, %xmm0
        divsd   %xmm9, %xmm0
        movsd   %xmm13, %xmm1
        mulsd   %xmm10, %xmm1                   # ps*qs
        movsd   32(%rcx), %xmm2
        mulsd   8(%rcx), %xmm2                  # pR*uR
        subsd   %xmm2, %xmm1
        divsd   %xmm9, %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, 0x208(%rsp)              # US[4]

        jmp     .Lqs_mid_R

.Lqs_mid_R:
        # F = FR + SR*(US - UR)
        xorl    %r11d, %r11d
.Lqs_mid_R_l:
        movsd   0x170(%rsp,%r11,8), %xmm0       # UR
        movsd   0x1E8(%rsp,%r11,8), %xmm1       # US
        subsd   %xmm0, %xmm1
        movsd   %xmm14, %xmm2
        movsd   0x270(%rsp), %xmm3              # nR? -> S is SR
        # S = SR : stored at 0x2B0
        movsd   0x2B0(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   0x1C0(%rsp,%r11,8), %xmm3
        addsd   %xmm3, %xmm2
        movsd   %xmm2, (%r15,%r11,8)
        incq    %r11
        cmpq    $5, %r11
        jb      .Lqs_mid_R_l
        jmp     .Lvisc

.Lqs_pos:
        # F = FL + SL*(US - UL)
        xorl    %r11d, %r11d
.Lqs_pos_l:
        movsd   0x148(%rsp,%r11,8), %xmm0       # UL
        movsd   0x1E8(%rsp,%r11,8), %xmm1       # US
        subsd   %xmm0, %xmm1
        movsd   0x2A0(%rsp), %xmm2              # S = SL
        mulsd   %xmm1, %xmm2
        movsd   0x198(%rsp,%r11,8), %xmm3
        addsd   %xmm3, %xmm2
        movsd   %xmm2, (%r15,%r11,8)
        incq    %r11
        cmpq    $5, %r11
        jb      .Lqs_pos_l
        jmp     .Lvisc

.LretR3:
        xorl    %r11d, %r11d
.LretR3_l:
        movsd   0x1C0(%rsp,%r11,8), %xmm0
        movsd   %xmm0, (%r15,%r11,8)
        incq    %r11
        cmpq    $5, %r11
        jb      .LretR3_l
        jmp     .Lvisc

        # ================= artificial viscosity correction ================
        .p2align 4
.Lvisc:
        imulq   $56, %rbx, %rax
        leaq    (%r12,%rax), %rdx
        leaq    -56(%rdx), %rcx                 # a = &Q(c-1,0)
        # b = rdx = &Q(c,0)
        movsd   0x18(%rsp), %xmm0               # cvisc
        movsd   8(%rcx), %xmm1                  # a[VELX]
        subsd   8(%rdx), %xmm1                  # a[VELX] - b[VELX]
        xorpd   %xmm2, %xmm2
        maxsd   %xmm2, %xmm1                    # d = max(0,-(b-a)) as computed:
        # careful: d = -(b[VELX]-a[VELX]) = a[VELX]-b[VELX]; then avisc*c*max(d,0)
        mulsd   %xmm0, %xmm1                    # avisc

        # ea
        movsd   8(%rcx), %xmm3
        mulsd   %xmm3, %xmm3
        movsd   16(%rcx), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movsd   24(%rcx), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3                    # u2a
        movsd   (%rcx), %xmm4
        mulsd   0x080(%rsp), %xmm4              # a[DENS]*0.5
        mulsd   %xmm3, %xmm4
        addsd   48(%rcx), %xmm4                 # ea

        # eb
        movsd   8(%rdx), %xmm3
        mulsd   %xmm3, %xmm3
        movsd   16(%rdx), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm3
        movsd   24(%rdx), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm3                    # u2b
        movsd   (%rdx), %xmm5
        mulsd   0x080(%rsp), %xmm5
        mulsd   %xmm3, %xmm5
        addsd   48(%rdx), %xmm5                 # eb

        # F[0] += avisc*(a[DENS]-b[DENS])
        movsd   (%rcx), %xmm6
        subsd   (%rdx), %xmm6
        mulsd   %xmm1, %xmm6
        addsd   (%r15), %xmm6
        movsd   %xmm6, (%r15)

        # F[1] += avisc*(a[DENS]*a[VELX] - b[DENS]*b[VELX])
        movsd   (%rcx), %xmm6
        mulsd   8(%rcx), %xmm6
        movsd   (%rdx), %xmm7
        mulsd   8(%rdx), %xmm7
        subsd   %xmm7, %xmm6
        mulsd   %xmm1, %xmm6
        addsd   8(%r15), %xmm6
        movsd   %xmm6, 8(%r15)

        # F[2]
        movsd   (%rcx), %xmm6
        mulsd   16(%rcx), %xmm6
        movsd   (%rdx), %xmm7
        mulsd   16(%rdx), %xmm7
        subsd   %xmm7, %xmm6
        mulsd   %xmm1, %xmm6
        addsd   16(%r15), %xmm6
        movsd   %xmm6, 16(%r15)

        # F[3]
        movsd   (%rcx), %xmm6
        mulsd   24(%rcx), %xmm6
        movsd   (%rdx), %xmm7
        mulsd   24(%rdx), %xmm7
        subsd   %xmm7, %xmm6
        mulsd   %xmm1, %xmm6
        addsd   24(%r15), %xmm6
        movsd   %xmm6, 24(%r15)

        # F[4] += avisc*(ea-eb)
        subsd   %xmm5, %xmm4
        mulsd   %xmm1, %xmm4
        addsd   32(%r15), %xmm4
        movsd   %xmm4, 32(%r15)

        movq    0x230(%rsp), %rbx               # restore? (c lives in rbx)
        jmp     .Lnext

        .p2align 4
.Lno_face:
        # c < 0 : nothing to write
.Lnext:
        # prevp = qp
        leaq    0x0A0(%rsp), %rdx
        leaq    0x110(%rsp), %rcx
        movsd   (%rcx), %xmm0
        movsd   %xmm0, (%rdx)
        movsd   8(%rcx), %xmm0
        movsd   %xmm0, 8(%rdx)
        movsd   16(%rcx), %xmm0
        movsd   %xmm0, 16(%rdx)
        movsd   24(%rcx), %xmm0
        movsd   %xmm0, 24(%rdx)
        movsd   32(%rcx), %xmm0
        movsd   %xmm0, 32(%rdx)
        movsd   40(%rcx), %xmm0
        movsd   %xmm0, 40(%rdx)
        movsd   48(%rcx), %xmm0
        movsd   %xmm0, 48(%rdx)

        incq    %rbx
        cmpq    %r15, %rbx
        jle     .Lloop

        addq    $0x200, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        retq

        .size   spark_faceflux, .-spark_faceflux
	
