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
        subq    $520, %rsp

        movsd   %xmm0, 0(%rsp)          # tiny
        movsd   %xmm1, 8(%rsp)          # smalldens
        movsd   %xmm2, 16(%rsp)         # smallpres
        movsd   %xmm3, 24(%rsp)         # cvisc
        movsd   .Lc13(%rip), %xmm0
        divsd   .Lc12(%rip), %xmm0
        movsd   %xmm0, 32(%rsp)         # 13/12
        movsd   .Lc085(%rip), %xmm0
        subsd   .Lc075(%rip), %xmm0
        movsd   %xmm0, 40(%rsp)         # 0.85-0.75
        movsd   .Lc075(%rip), %xmm0
        subsd   .Lc025(%rip), %xmm0
        movsd   %xmm0, 48(%rsp)         # 0.75-0.25

        movq    %rdi, %rbx              # n
        movq    %rsi, %r12              # q
        movq    %rdx, %r13              # shock
        movq    %rcx, %r11              # hybrid
        movq    %r8,  %r14              # flux
        movq    $-1, %r15               # c
        leaq    168(%r12), %rbp         # pointer to cell -1

.Lcell:
        cmpq    %rbx, %r15
        jg      .Ldone

        # ---------------- flattening ----------------
        movsd   .Lone(%rip), %xmm15
        movq    $-56, %rdx
.Lflat:
        leaq    (%rbp,%rdx), %rax
        movsd   88(%rax), %xmm0
        subsd   -24(%rax), %xmm0
        andpd   .Labsmask(%rip), %xmm0          # d1
        movsd   144(%rax), %xmm1
        subsd   -80(%rax), %xmm1
        andpd   .Labsmask(%rip), %xmm1          # d2
        maxsd   .Lc1em99(%rip), %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2                    # beta
        movsd   40(%rax), %xmm3
        mulsd   32(%rax), %xmm3
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4                    # z
        movsd   .Lc085(%rip), %xmm5
        subsd   %xmm2, %xmm5
        divsd   40(%rsp), %xmm5
        minsd   .Lone(%rip), %xmm5
        xorpd   %xmm6, %xmm6
        maxsd   %xmm6, %xmm5                    # g
        movsd   64(%rax), %xmm6
        ucomisd -48(%rax), %xmm6
        jae     .Lflat_else
        movsd   .Lc075(%rip), %xmm7
        subsd   %xmm4, %xmm7
        divsd   48(%rsp), %xmm7
        minsd   .Lone(%rip), %xmm7
        maxsd   %xmm7, %xmm5
        jmp     .Lflat_g
.Lflat_else:
        movsd   .Lone(%rip), %xmm5
.Lflat_g:
        minsd   %xmm5, %xmm15
        addq    $56, %rdx
        cmpq    $56, %rdx
        jle     .Lflat
        movsd   %xmm15, 56(%rsp)

        # ---------------- WENO ----------------
        xorl    %ecx, %ecx
.Lweno:
        leaq    (%rbp,%rcx,8), %rax
        movsd   -112(%rax), %xmm0
        movsd   -56(%rax), %xmm1
        movsd   0(%rax), %xmm2
        movsd   56(%rax), %xmm3
        movsd   112(%rax), %xmm4
        # b1
        movapd  %xmm1, %xmm5
        mulsd   .Ltwo(%rip), %xmm5
        movapd  %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   32(%rsp), %xmm6
        movapd  %xmm1, %xmm5
        mulsd   .Lfour(%rip), %xmm5
        movapd  %xmm0, %xmm7
        subsd   %xmm5, %xmm7
        movapd  %xmm2, %xmm5
        mulsd   .Lthree(%rip), %xmm5
        addsd   %xmm5, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .Lc025(%rip), %xmm7
        movapd  %xmm6, %xmm8
        addsd   %xmm7, %xmm8
        # b2
        movapd  %xmm2, %xmm5
        mulsd   .Ltwo(%rip), %xmm5
        movapd  %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   32(%rsp), %xmm6
        movapd  %xmm1, %xmm7
        subsd   %xmm3, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .Lc025(%rip), %xmm7
        movapd  %xmm6, %xmm9
        addsd   %xmm7, %xmm9
        # b3
        movapd  %xmm3, %xmm5
        mulsd   .Ltwo(%rip), %xmm5
        movapd  %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   32(%rsp), %xmm6
        movapd  %xmm2, %xmm7
        mulsd   .Lthree(%rip), %xmm7
        movapd  %xmm3, %xmm5
        mulsd   .Lfour(%rip), %xmm5
        subsd   %xmm5, %xmm7
        addsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .Lc025(%rip), %xmm7
        movapd  %xmm6, %xmm10
        addsd   %xmm7, %xmm10
        # tau
        movapd  %xmm8, %xmm11
        subsd   %xmm10, %xmm11
        andpd   .Labsmask(%rip), %xmm11
        # c1,c2,c3
        addsd   .Lc1em36(%rip), %xmm8
        movapd  %xmm11, %xmm5
        divsd   %xmm8, %xmm5
        movsd   .Lone(%rip), %xmm8
        addsd   %xmm5, %xmm8
        addsd   .Lc1em36(%rip), %xmm9
        movapd  %xmm11, %xmm5
        divsd   %xmm9, %xmm5
        movsd   .Lone(%rip), %xmm9
        addsd   %xmm5, %xmm9
        addsd   .Lc1em36(%rip), %xmm10
        movapd  %xmm11, %xmm5
        divsd   %xmm10, %xmm5
        movsd   .Lone(%rip), %xmm10
        addsd   %xmm5, %xmm10
        # right weights
        movsd   .Lc01(%rip), %xmm11
        mulsd   %xmm8, %xmm11
        movsd   .Lc06(%rip), %xmm12
        mulsd   %xmm9, %xmm12
        movsd   .Lc03(%rip), %xmm13
        mulsd   %xmm10, %xmm13
        movapd  %xmm11, %xmm14
        addsd   %xmm12, %xmm14
        addsd   %xmm13, %xmm14
        divsd   %xmm14, %xmm11
        divsd   %xmm14, %xmm12
        divsd   %xmm14, %xmm13
        # r term1
        movapd  %xmm0, %xmm5
        mulsd   .Ltwo(%rip), %xmm5
        movapd  %xmm1, %xmm6
        mulsd   .Lseven(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movapd  %xmm2, %xmm6
        mulsd   .Leleven(%rip), %xmm6
        addsd   %xmm6, %xmm5
        mulsd   %xmm11, %xmm5
        divsd   .Lsix(%rip), %xmm5
        movapd  %xmm5, %xmm15
        # r term2
        movapd  %xmm2, %xmm5
        mulsd   .Lfive(%rip), %xmm5
        subsd   %xmm1, %xmm5
        movapd  %xmm3, %xmm6
        mulsd   .Ltwo(%rip), %xmm6
        addsd   %xmm6, %xmm5
        mulsd   %xmm12, %xmm5
        divsd   .Lsix(%rip), %xmm5
        addsd   %xmm5, %xmm15
        # r term3
        movapd  %xmm2, %xmm5
        mulsd   .Ltwo(%rip), %xmm5
        movapd  %xmm3, %xmm6
        mulsd   .Lfive(%rip), %xmm6
        addsd   %xmm6, %xmm5
        subsd   %xmm4, %xmm5
        mulsd   %xmm13, %xmm5
        divsd   .Lsix(%rip), %xmm5
        addsd   %xmm5, %xmm15
        # left weights
        movsd   .Lc03(%rip), %xmm11
        mulsd   %xmm8, %xmm11
        movsd   .Lc06(%rip), %xmm12
        mulsd   %xmm9, %xmm12
        movsd   .Lc01(%rip), %xmm13
        mulsd   %xmm10, %xmm13
        movapd  %xmm11, %xmm14
        addsd   %xmm12, %xmm14
        addsd   %xmm13, %xmm14
        divsd   %xmm14, %xmm11
        divsd   %xmm14, %xmm12
        divsd   %xmm14, %xmm13
        # l term1
        movapd  %xmm1, %xmm5
        mulsd   .Lfive(%rip), %xmm5
        subsd   %xmm0, %xmm5
        movapd  %xmm2, %xmm6
        mulsd   .Ltwo(%rip), %xmm6
        addsd   %xmm6, %xmm5
        mulsd   %xmm11, %xmm5
        divsd   .Lsix(%rip), %xmm5
        movapd  %xmm5, %xmm14
        # l term2
        movapd  %xmm1, %xmm5
        mulsd   .Ltwo(%rip), %xmm5
        movapd  %xmm2, %xmm6
        mulsd   .Lfive(%rip), %xmm6
        addsd   %xmm6, %xmm5
        subsd   %xmm3, %xmm5
        mulsd   %xmm12, %xmm5
        divsd   .Lsix(%rip), %xmm5
        addsd   %xmm5, %xmm14
        # l term3
        movapd  %xmm2, %xmm5
        mulsd   .Leleven(%rip), %xmm5
        movapd  %xmm3, %xmm6
        mulsd   .Lseven(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movapd  %xmm4, %xmm6
        mulsd   .Ltwo(%rip), %xmm6
        addsd   %xmm6, %xmm5
        mulsd   %xmm13, %xmm5
        divsd   .Lsix(%rip), %xmm5
        addsd   %xmm5, %xmm14
        # flattening blend
        movsd   56(%rsp), %xmm7
        movsd   .Lone(%rip), %xmm8
        subsd   %xmm7, %xmm8
        mulsd   %xmm2, %xmm8
        mulsd   %xmm7, %xmm15
        addsd   %xmm8, %xmm15
        mulsd   %xmm7, %xmm14
        addsd   %xmm8, %xmm14
        # monotonicity check
        movapd  %xmm15, %xmm9
        subsd   %xmm2, %xmm9
        movapd  %xmm2, %xmm10
        subsd   %xmm14, %xmm10
        mulsd   %xmm10, %xmm9
        xorpd   %xmm10, %xmm10
        ucomisd %xmm9, %xmm10           # 0 >= x  <=> x <= 0
        jb      .Lkeep
        movapd  %xmm2, %xmm15
        movapd  %xmm2, %xmm14
.Lkeep:
        movsd   %xmm15, 192(%rsp,%rcx,8)
        movsd   %xmm14, 128(%rsp,%rcx,8)
        incq    %rcx
        cmpq    $7, %rcx
        jl      .Lweno

        # clamp density / pressure
        movsd   192(%rsp), %xmm0
        maxsd   8(%rsp), %xmm0
        movsd   %xmm0, 192(%rsp)
        movsd   224(%rsp), %xmm0
        maxsd   16(%rsp), %xmm0
        movsd   %xmm0, 224(%rsp)
        movsd   128(%rsp), %xmm0
        maxsd   8(%rsp), %xmm0
        movsd   %xmm0, 128(%rsp)
        movsd   160(%rsp), %xmm0
        maxsd   16(%rsp), %xmm0
        movsd   %xmm0, 160(%rsp)

        testq   %r15, %r15
        js      .Lnext

        # ---------------- Riemann flux for face f = c ----------------
        xorpd   %xmm14, %xmm14
        movsd   0(%rsp), %xmm1
        movsd   64(%rsp), %xmm0
        ucomisd %xmm14, %xmm0
        jbe     1f
        ucomisd %xmm0, %xmm1
        ja      .Lzero
1:      movsd   96(%rsp), %xmm0
        ucomisd %xmm14, %xmm0
        jbe     2f
        ucomisd %xmm0, %xmm1
        ja      .Lzero
2:      movsd   128(%rsp), %xmm0
        ucomisd %xmm14, %xmm0
        jbe     3f
        ucomisd %xmm0, %xmm1
        ja      .Lzero
3:      movsd   160(%rsp), %xmm0
        ucomisd %xmm14, %xmm0
        jbe     4f
        ucomisd %xmm0, %xmm1
        ja      .Lzero
4:
        # ---- left state L (64) ----
        movsd   64(%rsp), %xmm0
        movsd   72(%rsp), %xmm1
        movsd   80(%rsp), %xmm2
        movsd   88(%rsp), %xmm3
        movsd   96(%rsp), %xmm4
        movsd   104(%rsp), %xmm5
        movsd   112(%rsp), %xmm6
        movapd  %xmm1, %xmm7
        mulsd   %xmm1, %xmm7
        movapd  %xmm2, %xmm8
        mulsd   %xmm2, %xmm8
        addsd   %xmm8, %xmm7
        movapd  %xmm3, %xmm8
        mulsd   %xmm3, %xmm8
        addsd   %xmm8, %xmm7
        movsd   .Lhalf(%rip), %xmm8
        mulsd   %xmm0, %xmm8
        mulsd   %xmm8, %xmm7
        addsd   %xmm6, %xmm7            # E_L
        movsd   %xmm7, 320(%rsp)
        movsd   %xmm0, 416(%rsp)
        movapd  %xmm0, %xmm8
        mulsd   %xmm1, %xmm8            # rho*u
        movsd   %xmm8, 424(%rsp)
        movsd   %xmm8, 336(%rsp)
        movapd  %xmm0, %xmm9
        mulsd   %xmm2, %xmm9
        movsd   %xmm9, 432(%rsp)
        movapd  %xmm0, %xmm9
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, 440(%rsp)
        movsd   %xmm7, 448(%rsp)
        movapd  %xmm8, %xmm9
        mulsd   %xmm1, %xmm9
        addsd   %xmm4, %xmm9
        movsd   %xmm9, 344(%rsp)
        movapd  %xmm8, %xmm9
        mulsd   %xmm2, %xmm9
        movsd   %xmm9, 352(%rsp)
        movapd  %xmm8, %xmm9
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, 360(%rsp)
        movapd  %xmm7, %xmm9
        addsd   %xmm4, %xmm9
        mulsd   %xmm1, %xmm9
        movsd   %xmm9, 368(%rsp)
        movapd  %xmm5, %xmm10
        mulsd   %xmm4, %xmm10
        divsd   %xmm0, %xmm10
        sqrtsd  %xmm10, %xmm10          # c_L
        movapd  %xmm1, %xmm11
        subsd   %xmm10, %xmm11
        movapd  %xmm1, %xmm12
        addsd   %xmm10, %xmm12
        # ---- right state R (128) ----
        movsd   128(%rsp), %xmm0
        movsd   136(%rsp), %xmm1
        movsd   144(%rsp), %xmm2
        movsd   152(%rsp), %xmm3
        movsd   160(%rsp), %xmm4
        movsd   168(%rsp), %xmm5
        movsd   176(%rsp), %xmm6
        movapd  %xmm1, %xmm7
        mulsd   %xmm1, %xmm7
        movapd  %xmm2, %xmm8
        mulsd   %xmm2, %xmm8
        addsd   %xmm8, %xmm7
        movapd  %xmm3, %xmm8
        mulsd   %xmm3, %xmm8
        addsd   %xmm8, %xmm7
        movsd   .Lhalf(%rip), %xmm8
        mulsd   %xmm0, %xmm8
        mulsd   %xmm8, %xmm7
        addsd   %xmm6, %xmm7            # E_R
        movsd   %xmm7, 328(%rsp)
        movsd   %xmm0, 456(%rsp)
        movapd  %xmm0, %xmm8
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, 464(%rsp)
        movsd   %xmm8, 376(%rsp)
        movapd  %xmm0, %xmm9
        mulsd   %xmm2, %xmm9
        movsd   %xmm9, 472(%rsp)
        movapd  %xmm0, %xmm9
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, 480(%rsp)
        movsd   %xmm7, 488(%rsp)
        movapd  %xmm8, %xmm9
        mulsd   %xmm1, %xmm9
        addsd   %xmm4, %xmm9
        movsd   %xmm9, 384(%rsp)
        movapd  %xmm8, %xmm9
        mulsd   %xmm2, %xmm9
        movsd   %xmm9, 392(%rsp)
        movapd  %xmm8, %xmm9
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, 400(%rsp)
        movapd  %xmm7, %xmm9
        addsd   %xmm4, %xmm9
        mulsd   %xmm1, %xmm9
        movsd   %xmm9, 408(%rsp)
        movapd  %xmm5, %xmm10
        mulsd   %xmm4, %xmm10
        divsd   %xmm0, %xmm10
        sqrtsd  %xmm10, %xmm10          # c_R
        movapd  %xmm1, %xmm13
        subsd   %xmm10, %xmm13
        minsd   %xmm13, %xmm11          # SL
        movapd  %xmm1, %xmm13
        addsd   %xmm10, %xmm13
        maxsd   %xmm13, %xmm12          # SR
        movsd   %xmm11, 304(%rsp)
        movsd   %xmm12, 312(%rsp)

        xorpd   %xmm14, %xmm14
        testq   %r11, %r11
        jz      .Lhllc
        movq    (%r13,%r15,8), %rax
        orq     8(%r13,%r15,8), %rax
        jz      .Lhllc

        # ---- HLL ----
        ucomisd %xmm14, %xmm11
        ja      .LcopyFL
        ucomisd %xmm12, %xmm14
        ja      .LcopyFR
        movapd  %xmm12, %xmm13
        subsd   %xmm11, %xmm13          # SR-SL
        movapd  %xmm12, %xmm10
        mulsd   %xmm11, %xmm10          # SR*SL
        xorl    %eax, %eax
.Lhll_loop:
        movapd  %xmm12, %xmm0
        mulsd   336(%rsp,%rax,8), %xmm0
        movapd  %xmm11, %xmm1
        mulsd   376(%rsp,%rax,8), %xmm1
        subsd   %xmm1, %xmm0
        movsd   456(%rsp,%rax,8), %xmm1
        subsd   416(%rsp,%rax,8), %xmm1
        mulsd   %xmm10, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm13, %xmm0
        movsd   %xmm0, 256(%rsp,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jl      .Lhll_loop
        jmp     .Lvisc

        # ---- HLLC ----
.Lhllc:
        ucomisd %xmm14, %xmm11
        jae     .LcopyFL
        movapd  %xmm12, %xmm0
        subsd   136(%rsp), %xmm0        # SR-uR
        movapd  %xmm11, %xmm1
        subsd   72(%rsp), %xmm1         # SL-uL
        movsd   376(%rsp), %xmm2        # rhoR*uR
        mulsd   %xmm0, %xmm2
        movsd   336(%rsp), %xmm3        # rhoL*uL
        mulsd   %xmm1, %xmm3
        subsd   %xmm3, %xmm2
        addsd   96(%rsp), %xmm2
        subsd   160(%rsp), %xmm2
        movsd   128(%rsp), %xmm4
        mulsd   %xmm0, %xmm4
        movsd   64(%rsp), %xmm5
        mulsd   %xmm1, %xmm5            # rhoL*(SL-uL)
        subsd   %xmm5, %xmm4
        movapd  %xmm2, %xmm6
        divsd   %xmm4, %xmm6            # qs
        movapd  %xmm6, %xmm8
        subsd   72(%rsp), %xmm8
        movapd  %xmm5, %xmm7
        mulsd   %xmm8, %xmm7
        addsd   96(%rsp), %xmm7         # ps
        ucomisd %xmm14, %xmm6
        jae     .LKL
        ucomisd %xmm14, %xmm12
        jae     .LKR
        jmp     .LcopyFR
.LKL:
        leaq    64(%rsp), %rsi
        leaq    336(%rsp), %rdi
        leaq    416(%rsp), %r9
        movapd  %xmm11, %xmm9
        movsd   320(%rsp), %xmm10
        jmp     .Lstar
.LKR:
        leaq    128(%rsp), %rsi
        leaq    376(%rsp), %rdi
        leaq    456(%rsp), %r9
        movapd  %xmm12, %xmm9
        movsd   328(%rsp), %xmm10
.Lstar:
        movapd  %xmm9, %xmm13
        subsd   %xmm6, %xmm13           # d
        movapd  %xmm9, %xmm0
        subsd   8(%rsi), %xmm0          # S-uK
        movsd   0(%rsi), %xmm1
        mulsd   %xmm0, %xmm1
        divsd   %xmm13, %xmm1           # Us0
        movapd  %xmm1, %xmm2
        mulsd   %xmm6, %xmm2            # Us1
        movsd   16(%r9), %xmm3
        mulsd   %xmm0, %xmm3
        divsd   %xmm13, %xmm3           # Us2
        movsd   24(%r9), %xmm4
        mulsd   %xmm0, %xmm4
        divsd   %xmm13, %xmm4           # Us3
        movapd  %xmm10, %xmm5
        mulsd   %xmm0, %xmm5
        divsd   %xmm13, %xmm5
        movapd  %xmm7, %xmm8
        mulsd   %xmm6, %xmm8
        movsd   32(%rsi), %xmm15
        mulsd   8(%rsi), %xmm15
        subsd   %xmm15, %xmm8
        divsd   %xmm13, %xmm8
        addsd   %xmm8, %xmm5            # Us4
        subsd   0(%r9), %xmm1
        mulsd   %xmm9, %xmm1
        addsd   0(%rdi), %xmm1
        movsd   %xmm1, 256(%rsp)
        subsd   8(%r9), %xmm2
        mulsd   %xmm9, %xmm2
        addsd   8(%rdi), %xmm2
        movsd   %xmm2, 264(%rsp)
        subsd   16(%r9), %xmm3
        mulsd   %xmm9, %xmm3
        addsd   16(%rdi), %xmm3
        movsd   %xmm3, 272(%rsp)
        subsd   24(%r9), %xmm4
        mulsd   %xmm9, %xmm4
        addsd   24(%rdi), %xmm4
        movsd   %xmm4, 280(%rsp)
        subsd   32(%r9), %xmm5
        mulsd   %xmm9, %xmm5
        addsd   32(%rdi), %xmm5
        movsd   %xmm5, 288(%rsp)
        jmp     .Lvisc

.LcopyFL:
        leaq    336(%rsp), %rsi
        jmp     .Lcopy
.LcopyFR:
        leaq    376(%rsp), %rsi
.Lcopy:
        movupd  0(%rsi), %xmm0
        movupd  %xmm0, 256(%rsp)
        movupd  16(%rsi), %xmm0
        movupd  %xmm0, 272(%rsp)
        movsd   32(%rsi), %xmm0
        movsd   %xmm0, 288(%rsp)
        jmp     .Lvisc

.Lzero:
        xorpd   %xmm0, %xmm0
        movupd  %xmm0, 256(%rsp)
        movupd  %xmm0, 272(%rsp)
        movsd   %xmm0, 288(%rsp)

        # ---------------- artificial viscosity ----------------
.Lvisc:
        xorpd   %xmm14, %xmm14
        movsd   8(%rbp), %xmm15
        subsd   -48(%rbp), %xmm15
        xorpd   .Lsignmask(%rip), %xmm15
        maxsd   %xmm14, %xmm15
        mulsd   24(%rsp), %xmm15        # nu

        # C_A (cell f-1 at rbp-56)
        movsd   -56(%rbp), %xmm1        # rho
        movsd   -48(%rbp), %xmm6        # u
        movsd   -40(%rbp), %xmm7        # v
        movsd   -32(%rbp), %xmm8        # w
        movapd  %xmm1, %xmm2
        mulsd   %xmm6, %xmm2
        movapd  %xmm1, %xmm3
        mulsd   %xmm7, %xmm3
        movapd  %xmm1, %xmm4
        mulsd   %xmm8, %xmm4
        mulsd   %xmm6, %xmm6
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm6
        movapd  %xmm1, %xmm5
        mulsd   .Lhalf(%rip), %xmm5
        mulsd   %xmm6, %xmm5
        addsd   -8(%rbp), %xmm5

        # C_B (cell f at rbp)
        movsd   0(%rbp), %xmm9
        movsd   8(%rbp), %xmm6
        movsd   16(%rbp), %xmm7
        movsd   24(%rbp), %xmm8
        movapd  %xmm9, %xmm10
        mulsd   %xmm6, %xmm10
        movapd  %xmm9, %xmm11
        mulsd   %xmm7, %xmm11
        movapd  %xmm9, %xmm12
        mulsd   %xmm8, %xmm12
        mulsd   %xmm6, %xmm6
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm6
        movapd  %xmm9, %xmm13
        mulsd   .Lhalf(%rip), %xmm13
        mulsd   %xmm6, %xmm13
        addsd   48(%rbp), %xmm13

        leaq    (%r15,%r15,4), %rax
        leaq    (%r14,%rax,8), %rax

        subsd   %xmm9, %xmm1
        mulsd   %xmm15, %xmm1
        addsd   256(%rsp), %xmm1
        movsd   %xmm1, 0(%rax)
        subsd   %xmm10, %xmm2
        mulsd   %xmm15, %xmm2
        addsd   264(%rsp), %xmm2
        movsd   %xmm2, 8(%rax)
        subsd   %xmm11, %xmm3
        mulsd   %xmm15, %xmm3
        addsd   272(%rsp), %xmm3
        movsd   %xmm3, 16(%rax)
        subsd   %xmm12, %xmm4
        mulsd   %xmm15, %xmm4
        addsd   280(%rsp), %xmm4
        movsd   %xmm4, 24(%rax)
        subsd   %xmm13, %xmm5
        mulsd   %xmm15, %xmm5
        addsd   288(%rsp), %xmm5
        movsd   %xmm5, 32(%rax)

.Lnext:
        movupd  192(%rsp), %xmm0
        movupd  %xmm0, 64(%rsp)
        movupd  208(%rsp), %xmm0
        movupd  %xmm0, 80(%rsp)
        movupd  224(%rsp), %xmm0
        movupd  %xmm0, 96(%rsp)
        movsd   240(%rsp), %xmm0
        movsd   %xmm0, 112(%rsp)
        incq    %r15
        addq    $56, %rbp
        jmp     .Lcell

.Ldone:
        addq    $520, %rsp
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
.Lone:      .double 1.0
.Lhalf:     .double 0.5
.Lc025:     .double 0.25
.Ltwo:      .double 2.0
.Lthree:    .double 3.0
.Lfour:     .double 4.0
.Lfive:     .double 5.0
.Lsix:      .double 6.0
.Lseven:    .double 7.0
.Leleven:   .double 11.0
.Lc12:      .double 12.0
.Lc13:      .double 13.0
.Lc085:     .double 0.85
.Lc075:     .double 0.75
.Lc01:      .double 0.1
.Lc06:      .double 0.6
.Lc03:      .double 0.3
.Lc1em99:   .double 1e-99
.Lc1em36:   .double 1e-36

        .section .note.GNU-stack,"",@progbits
