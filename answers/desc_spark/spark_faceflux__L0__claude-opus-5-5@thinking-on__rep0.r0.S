        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $440, %rsp
        # stack: prevp 0, qm 64, qp 128, UL 192, UR 232, FL 272, FR 312
        #        tiny 352, smalldens 360, smallpres 368, cvisc 376
        movq    %rdi, %r12              # n
        movq    %rdx, %rbx              # shock
        movq    %rcx, %rbp              # hybrid
        leaq    168(%rsi), %r13         # &Q(-1,0)
        leaq    -40(%r8), %r15          # flux + 5*(-1)
        movq    $-1, %r14               # c
        movsd   %xmm0, 352(%rsp)
        movsd   %xmm1, 360(%rsp)
        movsd   %xmm2, 368(%rsp)
        movsd   %xmm3, 376(%rsp)

.Lcell:
        # ---------------- flattening ----------------
        movsd   .Lone(%rip), %xmm15     # m
        movsd   .L085(%rip), %xmm13
        subsd   .L075(%rip), %xmm13     # 0.85-0.75
        leaq    -56(%r13), %rax
        movl    $3, %ecx
.Lflat:
        movsd   88(%rax), %xmm0
        subsd   -24(%rax), %xmm0        # dp
        movsd   144(%rax), %xmm1
        subsd   -80(%rax), %xmm1        # dp2
        andpd   .Labsmask(%rip), %xmm0
        andpd   .Labsmask(%rip), %xmm1
        maxsd   .L1em99(%rip), %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2            # beta
        movsd   40(%rax), %xmm3
        mulsd   32(%rax), %xmm3
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4            # z
        movsd   .L085(%rip), %xmm5
        subsd   %xmm2, %xmm5
        divsd   %xmm13, %xmm5
        minsd   .Lone(%rip), %xmm5
        xorpd   %xmm6, %xmm6
        maxsd   %xmm6, %xmm5            # f
        movsd   -48(%rax), %xmm6        # VELX(ii-1)
        ucomisd 64(%rax), %xmm6         # VELX(ii-1) > VELX(ii+1) ?
        ja      .Lfcomp
        movsd   .Lone(%rip), %xmm5
        jmp     .Lfmin
.Lfcomp:
        movsd   .L075(%rip), %xmm7
        subsd   %xmm4, %xmm7
        divsd   .Lhalf(%rip), %xmm7
        minsd   .Lone(%rip), %xmm7
        maxsd   %xmm7, %xmm5
.Lfmin:
        minsd   %xmm5, %xmm15
        addq    $56, %rax
        decl    %ecx
        jnz     .Lflat

        movsd   .Lone(%rip), %xmm14
        subsd   %xmm15, %xmm14          # 1-f

        # ---------------- reconstruct ----------------
        xorl    %ecx, %ecx
        movq    %r13, %rax
.Lrec:
        movsd   -112(%rax), %xmm0
        movsd   -56(%rax), %xmm1
        movsd   (%rax), %xmm2
        movsd   56(%rax), %xmm3
        movsd   112(%rax), %xmm4
        # b1
        movapd  %xmm1, %xmm5
        addsd   %xmm1, %xmm5
        movapd  %xmm0, %xmm8
        subsd   %xmm5, %xmm8
        addsd   %xmm2, %xmm8
        movapd  %xmm1, %xmm5
        mulsd   .Lfour(%rip), %xmm5
        movapd  %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        movapd  %xmm2, %xmm5
        mulsd   .Lthree(%rip), %xmm5
        addsd   %xmm5, %xmm6
        mulsd   %xmm8, %xmm8
        mulsd   .L13_12(%rip), %xmm8
        mulsd   %xmm6, %xmm6
        mulsd   .Lquarter(%rip), %xmm6
        addsd   %xmm6, %xmm8
        # b2
        movapd  %xmm2, %xmm5
        addsd   %xmm2, %xmm5
        movapd  %xmm1, %xmm9
        subsd   %xmm5, %xmm9
        addsd   %xmm3, %xmm9
        movapd  %xmm1, %xmm6
        subsd   %xmm3, %xmm6
        mulsd   %xmm9, %xmm9
        mulsd   .L13_12(%rip), %xmm9
        mulsd   %xmm6, %xmm6
        mulsd   .Lquarter(%rip), %xmm6
        addsd   %xmm6, %xmm9
        # b3
        movapd  %xmm3, %xmm5
        addsd   %xmm3, %xmm5
        movapd  %xmm2, %xmm10
        subsd   %xmm5, %xmm10
        addsd   %xmm4, %xmm10
        movapd  %xmm2, %xmm6
        mulsd   .Lthree(%rip), %xmm6
        movapd  %xmm3, %xmm5
        mulsd   .Lfour(%rip), %xmm5
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm10, %xmm10
        mulsd   .L13_12(%rip), %xmm10
        mulsd   %xmm6, %xmm6
        mulsd   .Lquarter(%rip), %xmm6
        addsd   %xmm6, %xmm10
        # tau
        movapd  %xmm8, %xmm11
        subsd   %xmm10, %xmm11
        andpd   .Labsmask(%rip), %xmm11
        addsd   .L1em36(%rip), %xmm8
        movapd  %xmm11, %xmm5
        divsd   %xmm8, %xmm5
        addsd   .Lone(%rip), %xmm5
        movapd  %xmm5, %xmm8
        addsd   .L1em36(%rip), %xmm9
        movapd  %xmm11, %xmm5
        divsd   %xmm9, %xmm5
        addsd   .Lone(%rip), %xmm5
        movapd  %xmm5, %xmm9
        addsd   .L1em36(%rip), %xmm10
        movapd  %xmm11, %xmm5
        divsd   %xmm10, %xmm5
        addsd   .Lone(%rip), %xmm5
        movapd  %xmm5, %xmm10
        # ---- up ----
        movsd   .L01(%rip), %xmm5
        mulsd   %xmm8, %xmm5
        movsd   .L06(%rip), %xmm6
        mulsd   %xmm9, %xmm6
        movsd   .L03(%rip), %xmm7
        mulsd   %xmm10, %xmm7
        movapd  %xmm5, %xmm11
        addsd   %xmm6, %xmm11
        addsd   %xmm7, %xmm11
        movsd   .Lone(%rip), %xmm12
        divsd   %xmm11, %xmm12
        mulsd   %xmm12, %xmm5
        mulsd   %xmm12, %xmm6
        mulsd   %xmm12, %xmm7
        movsd   .L1_3(%rip), %xmm11
        mulsd   %xmm0, %xmm11
        movsd   .Lm7_6(%rip), %xmm12
        mulsd   %xmm1, %xmm12
        addsd   %xmm12, %xmm11
        movsd   .L11_6(%rip), %xmm12
        mulsd   %xmm2, %xmm12
        addsd   %xmm12, %xmm11
        mulsd   %xmm11, %xmm5
        movsd   .Lm1_6(%rip), %xmm11
        mulsd   %xmm1, %xmm11
        movsd   .L5_6(%rip), %xmm12
        mulsd   %xmm2, %xmm12
        addsd   %xmm12, %xmm11
        movsd   .L1_3(%rip), %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm11
        mulsd   %xmm11, %xmm6
        movsd   .L1_3(%rip), %xmm11
        mulsd   %xmm2, %xmm11
        movsd   .L5_6(%rip), %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm11
        movsd   .Lm1_6(%rip), %xmm12
        mulsd   %xmm4, %xmm12
        addsd   %xmm12, %xmm11
        mulsd   %xmm11, %xmm7
        addsd   %xmm6, %xmm5
        addsd   %xmm7, %xmm5
        mulsd   %xmm15, %xmm5
        movapd  %xmm14, %xmm12
        mulsd   %xmm2, %xmm12
        addsd   %xmm12, %xmm5
        movapd  %xmm5, %xmm13           # up
        # ---- um ----
        movsd   .L03(%rip), %xmm5
        mulsd   %xmm8, %xmm5
        movsd   .L06(%rip), %xmm6
        mulsd   %xmm9, %xmm6
        movsd   .L01(%rip), %xmm7
        mulsd   %xmm10, %xmm7
        movapd  %xmm5, %xmm11
        addsd   %xmm6, %xmm11
        addsd   %xmm7, %xmm11
        movsd   .Lone(%rip), %xmm12
        divsd   %xmm11, %xmm12
        mulsd   %xmm12, %xmm5
        mulsd   %xmm12, %xmm6
        mulsd   %xmm12, %xmm7
        movsd   .Lm1_6(%rip), %xmm11
        mulsd   %xmm0, %xmm11
        movsd   .L5_6(%rip), %xmm12
        mulsd   %xmm1, %xmm12
        addsd   %xmm12, %xmm11
        movsd   .L1_3(%rip), %xmm12
        mulsd   %xmm2, %xmm12
        addsd   %xmm12, %xmm11
        mulsd   %xmm11, %xmm5
        movsd   .L1_3(%rip), %xmm11
        mulsd   %xmm1, %xmm11
        movsd   .L5_6(%rip), %xmm12
        mulsd   %xmm2, %xmm12
        addsd   %xmm12, %xmm11
        movsd   .Lm1_6(%rip), %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm11
        mulsd   %xmm11, %xmm6
        movsd   .L11_6(%rip), %xmm11
        mulsd   %xmm2, %xmm11
        movsd   .Lm7_6(%rip), %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm11
        movsd   .L1_3(%rip), %xmm12
        mulsd   %xmm4, %xmm12
        addsd   %xmm12, %xmm11
        mulsd   %xmm11, %xmm7
        addsd   %xmm6, %xmm5
        addsd   %xmm7, %xmm5
        mulsd   %xmm15, %xmm5
        movapd  %xmm14, %xmm12
        mulsd   %xmm2, %xmm12
        addsd   %xmm12, %xmm5           # um
        # monotonicity check
        movapd  %xmm13, %xmm6
        subsd   %xmm2, %xmm6
        movapd  %xmm2, %xmm7
        subsd   %xmm5, %xmm7
        mulsd   %xmm7, %xmm6
        xorpd   %xmm7, %xmm7
        ucomisd %xmm6, %xmm7
        jb      .Lrecstore
        movapd  %xmm2, %xmm13
        movapd  %xmm2, %xmm5
.Lrecstore:
        movsd   %xmm13, 128(%rsp,%rcx,8)
        movsd   %xmm5, 64(%rsp,%rcx,8)
        addq    $8, %rax
        incl    %ecx
        cmpl    $7, %ecx
        jne     .Lrec

        movsd   360(%rsp), %xmm0
        maxsd   128(%rsp), %xmm0
        movsd   %xmm0, 128(%rsp)
        movsd   368(%rsp), %xmm0
        maxsd   160(%rsp), %xmm0
        movsd   %xmm0, 160(%rsp)
        movsd   360(%rsp), %xmm0
        maxsd   64(%rsp), %xmm0
        movsd   %xmm0, 64(%rsp)
        movsd   368(%rsp), %xmm0
        maxsd   96(%rsp), %xmm0
        movsd   %xmm0, 96(%rsp)

        testq   %r14, %r14
        js      .Lcopyprev

        # ---------------- riemann ----------------
        xorl    %r9d, %r9d
        testq   %rbp, %rbp
        jz      .Lhlldone
        cmpq    $0, (%rbx,%r14,8)
        jne     .Lhllset
        cmpq    $0, 8(%rbx,%r14,8)
        je      .Lhlldone
.Lhllset:
        movl    $1, %r9d
.Lhlldone:
        movsd   0(%rsp), %xmm0          # rL
        movsd   8(%rsp), %xmm1          # uL
        movsd   32(%rsp), %xmm2         # pL
        movsd   64(%rsp), %xmm3         # rR
        movsd   72(%rsp), %xmm4         # uR
        movsd   96(%rsp), %xmm5         # pR
        movsd   352(%rsp), %xmm6        # tiny
        xorpd   %xmm7, %xmm7
        ucomisd %xmm0, %xmm6
        jbe     .Lt1
        ucomisd %xmm7, %xmm0
        ja      .Lzero
.Lt1:   ucomisd %xmm3, %xmm6
        jbe     .Lt2
        ucomisd %xmm7, %xmm3
        ja      .Lzero
.Lt2:   ucomisd %xmm2, %xmm6
        jbe     .Lt3
        ucomisd %xmm7, %xmm2
        ja      .Lzero
.Lt3:   ucomisd %xmm5, %xmm6
        jbe     .Lt4
        ucomisd %xmm7, %xmm5
        ja      .Lzero
.Lt4:
        movsd   40(%rsp), %xmm8
        mulsd   %xmm2, %xmm8
        divsd   %xmm0, %xmm8
        sqrtsd  %xmm8, %xmm8            # cL
        movsd   104(%rsp), %xmm9
        mulsd   %xmm5, %xmm9
        divsd   %xmm3, %xmm9
        sqrtsd  %xmm9, %xmm9            # cR
        movapd  %xmm1, %xmm10
        subsd   %xmm8, %xmm10
        movapd  %xmm4, %xmm12
        subsd   %xmm9, %xmm12
        minsd   %xmm12, %xmm10          # SL
        movapd  %xmm1, %xmm11
        addsd   %xmm8, %xmm11
        movapd  %xmm4, %xmm12
        addsd   %xmm9, %xmm12
        maxsd   %xmm12, %xmm11          # SR

        # left states
        movsd   %xmm0, 192(%rsp)
        movapd  %xmm0, %xmm12
        mulsd   %xmm1, %xmm12
        movsd   %xmm12, 200(%rsp)
        movsd   %xmm12, 272(%rsp)
        movapd  %xmm12, %xmm13
        mulsd   %xmm1, %xmm13
        addsd   %xmm2, %xmm13
        movsd   %xmm13, 280(%rsp)
        movsd   16(%rsp), %xmm13
        mulsd   %xmm12, %xmm13
        movsd   %xmm13, 288(%rsp)
        movsd   24(%rsp), %xmm13
        mulsd   %xmm12, %xmm13
        movsd   %xmm13, 296(%rsp)
        movsd   16(%rsp), %xmm13
        mulsd   %xmm0, %xmm13
        movsd   %xmm13, 208(%rsp)
        movsd   24(%rsp), %xmm13
        mulsd   %xmm0, %xmm13
        movsd   %xmm13, 216(%rsp)
        movapd  %xmm1, %xmm12
        mulsd   %xmm1, %xmm12
        movsd   16(%rsp), %xmm13
        mulsd   %xmm13, %xmm13
        addsd   %xmm13, %xmm12
        movsd   24(%rsp), %xmm13
        mulsd   %xmm13, %xmm13
        addsd   %xmm13, %xmm12
        movsd   .Lhalf(%rip), %xmm13
        mulsd   %xmm0, %xmm13
        mulsd   %xmm12, %xmm13
        addsd   48(%rsp), %xmm13
        movsd   %xmm13, 224(%rsp)
        addsd   %xmm2, %xmm13
        mulsd   %xmm1, %xmm13
        movsd   %xmm13, 304(%rsp)
        # right states
        movsd   %xmm3, 232(%rsp)
        movapd  %xmm3, %xmm12
        mulsd   %xmm4, %xmm12
        movsd   %xmm12, 240(%rsp)
        movsd   %xmm12, 312(%rsp)
        movapd  %xmm12, %xmm13
        mulsd   %xmm4, %xmm13
        addsd   %xmm5, %xmm13
        movsd   %xmm13, 320(%rsp)
        movsd   80(%rsp), %xmm13
        mulsd   %xmm12, %xmm13
        movsd   %xmm13, 328(%rsp)
        movsd   88(%rsp), %xmm13
        mulsd   %xmm12, %xmm13
        movsd   %xmm13, 336(%rsp)
        movsd   80(%rsp), %xmm13
        mulsd   %xmm3, %xmm13
        movsd   %xmm13, 248(%rsp)
        movsd   88(%rsp), %xmm13
        mulsd   %xmm3, %xmm13
        movsd   %xmm13, 256(%rsp)
        movapd  %xmm4, %xmm12
        mulsd   %xmm4, %xmm12
        movsd   80(%rsp), %xmm13
        mulsd   %xmm13, %xmm13
        addsd   %xmm13, %xmm12
        movsd   88(%rsp), %xmm13
        mulsd   %xmm13, %xmm13
        addsd   %xmm13, %xmm12
        movsd   .Lhalf(%rip), %xmm13
        mulsd   %xmm3, %xmm13
        mulsd   %xmm12, %xmm13
        addsd   112(%rsp), %xmm13
        movsd   %xmm13, 264(%rsp)
        addsd   %xmm5, %xmm13
        mulsd   %xmm4, %xmm13
        movsd   %xmm13, 344(%rsp)

        xorpd   %xmm7, %xmm7
        testl   %r9d, %r9d
        jz      .Lhllc
        # ---- HLL ----
        ucomisd %xmm7, %xmm10
        ja      .LcopyFL
        ucomisd %xmm11, %xmm7
        ja      .LcopyFR
        movapd  %xmm11, %xmm12
        subsd   %xmm10, %xmm12          # SR-SL
        movapd  %xmm11, %xmm13
        mulsd   %xmm10, %xmm13          # SR*SL
        xorl    %ecx, %ecx
.Lhllloop:
        movsd   272(%rsp,%rcx,8), %xmm6
        mulsd   %xmm11, %xmm6
        movsd   312(%rsp,%rcx,8), %xmm8
        mulsd   %xmm10, %xmm8
        subsd   %xmm8, %xmm6
        movsd   232(%rsp,%rcx,8), %xmm8
        subsd   192(%rsp,%rcx,8), %xmm8
        mulsd   %xmm13, %xmm8
        addsd   %xmm8, %xmm6
        divsd   %xmm12, %xmm6
        movsd   %xmm6, (%r15,%rcx,8)
        incl    %ecx
        cmpl    $5, %ecx
        jne     .Lhllloop
        jmp     .Lvisc

        # ---- HLLC ----
.Lhllc:
        ucomisd %xmm7, %xmm10
        jae     .LcopyFL
        movapd  %xmm11, %xmm12
        subsd   %xmm4, %xmm12           # nR
        movapd  %xmm10, %xmm13
        subsd   %xmm1, %xmm13           # nL
        movapd  %xmm3, %xmm6
        mulsd   %xmm4, %xmm6
        mulsd   %xmm12, %xmm6
        movapd  %xmm0, %xmm8
        mulsd   %xmm1, %xmm8
        mulsd   %xmm13, %xmm8
        subsd   %xmm8, %xmm6
        addsd   %xmm2, %xmm6
        subsd   %xmm5, %xmm6            # numerator
        movapd  %xmm3, %xmm8
        mulsd   %xmm12, %xmm8
        movapd  %xmm0, %xmm9
        mulsd   %xmm13, %xmm9
        subsd   %xmm9, %xmm8
        divsd   %xmm8, %xmm6            # qs
        movapd  %xmm0, %xmm9
        mulsd   %xmm13, %xmm9
        movapd  %xmm6, %xmm8
        subsd   %xmm1, %xmm8
        mulsd   %xmm8, %xmm9
        addsd   %xmm2, %xmm9            # ps
        ucomisd %xmm7, %xmm6
        jae     .Lleft
        ucomisd %xmm7, %xmm11
        jae     .Lright
        jmp     .LcopyFR
.Lleft:
        movapd  %xmm10, %xmm14          # S
        movapd  %xmm13, %xmm15          # n
        movapd  %xmm10, %xmm8
        subsd   %xmm6, %xmm8            # d
        movapd  %xmm2, %xmm12
        mulsd   %xmm1, %xmm12           # pL*uL
        leaq    192(%rsp), %rax
        leaq    272(%rsp), %rdx
        jmp     .Lstar
.Lright:
        movapd  %xmm11, %xmm14
        movapd  %xmm12, %xmm15
        movapd  %xmm11, %xmm8
        subsd   %xmm6, %xmm8
        movapd  %xmm5, %xmm12
        mulsd   %xmm4, %xmm12           # pR*uR
        leaq    232(%rsp), %rax
        leaq    312(%rsp), %rdx
.Lstar:
        movsd   (%rax), %xmm0
        mulsd   %xmm15, %xmm0
        divsd   %xmm8, %xmm0            # US0
        movapd  %xmm0, %xmm1
        mulsd   %xmm6, %xmm1            # US1
        movsd   16(%rax), %xmm2
        mulsd   %xmm15, %xmm2
        divsd   %xmm8, %xmm2            # US2
        movsd   24(%rax), %xmm3
        mulsd   %xmm15, %xmm3
        divsd   %xmm8, %xmm3            # US3
        movsd   32(%rax), %xmm4
        mulsd   %xmm15, %xmm4
        divsd   %xmm8, %xmm4
        movapd  %xmm9, %xmm5
        mulsd   %xmm6, %xmm5
        subsd   %xmm12, %xmm5
        divsd   %xmm8, %xmm5
        addsd   %xmm5, %xmm4            # US4
        subsd   (%rax), %xmm0
        mulsd   %xmm14, %xmm0
        addsd   (%rdx), %xmm0
        movsd   %xmm0, (%r15)
        subsd   8(%rax), %xmm1
        mulsd   %xmm14, %xmm1
        addsd   8(%rdx), %xmm1
        movsd   %xmm1, 8(%r15)
        subsd   16(%rax), %xmm2
        mulsd   %xmm14, %xmm2
        addsd   16(%rdx), %xmm2
        movsd   %xmm2, 16(%r15)
        subsd   24(%rax), %xmm3
        mulsd   %xmm14, %xmm3
        addsd   24(%rdx), %xmm3
        movsd   %xmm3, 24(%r15)
        subsd   32(%rax), %xmm4
        mulsd   %xmm14, %xmm4
        addsd   32(%rdx), %xmm4
        movsd   %xmm4, 32(%r15)
        jmp     .Lvisc

.LcopyFL:
        xorl    %ecx, %ecx
.LcFL:  movsd   272(%rsp,%rcx,8), %xmm0
        movsd   %xmm0, (%r15,%rcx,8)
        incl    %ecx
        cmpl    $5, %ecx
        jne     .LcFL
        jmp     .Lvisc
.LcopyFR:
        xorl    %ecx, %ecx
.LcFR:  movsd   312(%rsp,%rcx,8), %xmm0
        movsd   %xmm0, (%r15,%rcx,8)
        incl    %ecx
        cmpl    $5, %ecx
        jne     .LcFR
        jmp     .Lvisc
.Lzero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, (%r15)
        movsd   %xmm0, 8(%r15)
        movsd   %xmm0, 16(%r15)
        movsd   %xmm0, 24(%r15)
        movsd   %xmm0, 32(%r15)

        # ---------------- artificial viscosity ----------------
.Lvisc:
        movsd   8(%r13), %xmm0
        subsd   -48(%r13), %xmm0
        xorpd   .Lsignmask(%rip), %xmm0
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   376(%rsp), %xmm0        # avisc

        movsd   -56(%r13), %xmm1
        subsd   (%r13), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   (%r15), %xmm1
        movsd   %xmm1, (%r15)

        movsd   -56(%r13), %xmm1
        mulsd   -48(%r13), %xmm1
        movsd   (%r13), %xmm2
        mulsd   8(%r13), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   8(%r15), %xmm1
        movsd   %xmm1, 8(%r15)

        movsd   -56(%r13), %xmm1
        mulsd   -40(%r13), %xmm1
        movsd   (%r13), %xmm2
        mulsd   16(%r13), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   16(%r15), %xmm1
        movsd   %xmm1, 16(%r15)

        movsd   -56(%r13), %xmm1
        mulsd   -32(%r13), %xmm1
        movsd   (%r13), %xmm2
        mulsd   24(%r13), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   24(%r15), %xmm1
        movsd   %xmm1, 24(%r15)

        # ea
        movsd   -48(%r13), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   -40(%r13), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   -32(%r13), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   -56(%r13), %xmm2
        mulsd   .Lhalf(%rip), %xmm2
        mulsd   %xmm1, %xmm2
        addsd   -8(%r13), %xmm2
        # eb
        movsd   8(%r13), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   16(%r13), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm1
        movsd   24(%r13), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm1
        movsd   (%r13), %xmm3
        mulsd   .Lhalf(%rip), %xmm3
        mulsd   %xmm1, %xmm3
        addsd   48(%r13), %xmm3
        subsd   %xmm3, %xmm2
        mulsd   %xmm0, %xmm2
        addsd   32(%r15), %xmm2
        movsd   %xmm2, 32(%r15)

.Lcopyprev:
        movsd   128(%rsp), %xmm0
        movsd   %xmm0, 0(%rsp)
        movsd   136(%rsp), %xmm0
        movsd   %xmm0, 8(%rsp)
        movsd   144(%rsp), %xmm0
        movsd   %xmm0, 16(%rsp)
        movsd   152(%rsp), %xmm0
        movsd   %xmm0, 24(%rsp)
        movsd   160(%rsp), %xmm0
        movsd   %xmm0, 32(%rsp)
        movsd   168(%rsp), %xmm0
        movsd   %xmm0, 40(%rsp)
        movsd   176(%rsp), %xmm0
        movsd   %xmm0, 48(%rsp)

        addq    $56, %r13
        addq    $40, %r15
        incq    %r14
        cmpq    %r12, %r14
        jle     .Lcell

        addq    $440, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   spark_faceflux, .-spark_faceflux

        .section .rodata
        .align  16
.Labsmask:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lsignmask: .quad 0x8000000000000000, 0x8000000000000000
        .align  8
.Lone:      .quad 0x3ff0000000000000
.Lhalf:     .quad 0x3fe0000000000000
.Lthree:    .quad 0x4008000000000000
.Lfour:     .quad 0x4010000000000000
.Lquarter:  .quad 0x3fd0000000000000
.L13_12:    .quad 0x3FF1555555555555
.L1_3:      .quad 0x3FD5555555555555
.Lm7_6:     .quad 0xBFF2AAAAAAAAAAAB
.L11_6:     .quad 0x3FFD555555555555
.Lm1_6:     .quad 0xBFC5555555555555
.L5_6:      .quad 0x3FEAAAAAAAAAAAAB
.L01:       .quad 0x3FB999999999999A
.L06:       .quad 0x3FE3333333333333
.L03:       .quad 0x3FD3333333333333
.L085:      .quad 0x3FEB333333333333
.L075:      .quad 0x3FE8000000000000
.L1em99:    .double 1e-99
.L1em36:    .double 1e-36

        .section .note.GNU-stack,"",@progbits
