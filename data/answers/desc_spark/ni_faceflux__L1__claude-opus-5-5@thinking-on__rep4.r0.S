# ni_faceflux - x86-64 Linux, System V, GNU as (AT&T)
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres,
#                  double cvisc, double *flux)
# rdi=n rsi=q rdx=shock rcx=hybrid r8=flux
# xmm0=tiny xmm1=smalldens xmm2=smallpres xmm3=cvisc

        .section .rodata
        .align 16
.Labs:    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
.Lone:    .double 1.0
.Lhalf:   .double 0.5
.Ltwo:    .double 2.0
.Lthree:  .double 3.0
.Lfour:   .double 4.0
.Lfive:   .double 5.0
.Lsix:    .double 6.0
.Lseven:  .double 7.0
.Leleven: .double 11.0
.Lquart:  .double 0.25
.Lc1312:  .quad 0x3FF1555555555555
.Leps36:  .double 1e-36
.Leps99:  .double 1e-99
.Lc085:   .double 0.85
.Lc01:    .double 0.1
.Lc075:   .double 0.75
.Lc06:    .double 0.6
.Lc03:    .double 0.3

        .text

# conservative state of a cell/state at pointer p -> off(%rsp)
# leaves: xmm0=rho xmm1=u xmm4=rho*u xmm5=rho*v xmm6=rho*w xmm8=E
.macro CONS p, off
        movsd   0(\p), %xmm0
        movsd   8(\p), %xmm1
        movsd   16(\p), %xmm2
        movsd   24(\p), %xmm3
        movsd   %xmm0, \off(%rsp)
        movapd  %xmm0, %xmm4
        mulsd   %xmm1, %xmm4
        movsd   %xmm4, \off+8(%rsp)
        movapd  %xmm0, %xmm5
        mulsd   %xmm2, %xmm5
        movsd   %xmm5, \off+16(%rsp)
        movapd  %xmm0, %xmm6
        mulsd   %xmm3, %xmm6
        movsd   %xmm6, \off+24(%rsp)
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
        mulsd   %xmm7, %xmm8
        addsd   48(\p), %xmm8
        movsd   %xmm8, \off+32(%rsp)
.endm

# physical flux after CONS (same p)
.macro FLX p, foff
        movsd   %xmm4, \foff(%rsp)
        movapd  %xmm4, %xmm9
        mulsd   %xmm1, %xmm9
        addsd   32(\p), %xmm9
        movsd   %xmm9, \foff+8(%rsp)
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, \foff+16(%rsp)
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, \foff+24(%rsp)
        addsd   32(\p), %xmm8
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, \foff+32(%rsp)
.endm

# HLLC final component: Us in reg, offset i
.macro HC reg, i
        subsd   \i(%r11), \reg
        mulsd   %xmm13, \reg
        addsd   \i(%rbp), \reg
        movsd   \reg, 392+\i(%rsp)
.endm

        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $472, %rsp
        # 0 tiny, 8 smalldens, 16 smallpres, 24 cvisc, 32 flat, 40 1-flat
        # 64 bufA[7], 120 bufB[7], 176 curL[7]
        # 232 UL, 272 UR, 312 FL, 352 FR, 392 F
        movsd   %xmm0, 0(%rsp)
        movsd   %xmm1, 8(%rsp)
        movsd   %xmm2, 16(%rsp)
        movsd   %xmm3, 24(%rsp)

        leaq    112(%rsi), %r12         # cell -1
        movq    $-1, %rbx
        leaq    64(%rsp), %r13          # prevR
        leaq    120(%rsp), %r14         # curR
        leaq    176(%rsp), %r15         # curL

.Lcell:
        # ---------- flattening ----------
        movsd   32+56(%r12), %xmm0
        subsd   32-56(%r12), %xmm0
        andpd   .Labs(%rip), %xmm0      # d1
        movsd   32+112(%r12), %xmm1
        subsd   32-112(%r12), %xmm1
        andpd   .Labs(%rip), %xmm1      # d2
        maxsd   .Leps99(%rip), %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2            # b
        movsd   40(%r12), %xmm3
        mulsd   32(%r12), %xmm3
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4            # z
        movsd   .Lc085(%rip), %xmm5
        subsd   %xmm2, %xmm5
        divsd   .Lc01(%rip), %xmm5
        minsd   .Lone(%rip), %xmm5
        xorpd   %xmm6, %xmm6
        maxsd   %xmm6, %xmm5            # a
        movsd   .Lone(%rip), %xmm7      # g
        movsd   8+56(%r12), %xmm8
        ucomisd 8(%r12), %xmm8
        jae     .Lnog
        movsd   .Lc075(%rip), %xmm7
        subsd   %xmm4, %xmm7
        divsd   .Lhalf(%rip), %xmm7
        minsd   .Lone(%rip), %xmm7
        maxsd   %xmm5, %xmm7
.Lnog:
        minsd   .Lone(%rip), %xmm7
        movsd   %xmm7, 32(%rsp)
        movsd   .Lone(%rip), %xmm8
        subsd   %xmm7, %xmm8
        movsd   %xmm8, 40(%rsp)

        # ---------- reconstruction ----------
        xorl    %eax, %eax
.Lk:
        movsd   -112(%r12,%rax), %xmm0
        movsd   -56(%r12,%rax), %xmm1
        movsd   (%r12,%rax), %xmm2
        movsd   56(%r12,%rax), %xmm3
        movsd   112(%r12,%rax), %xmm4

        # b1
        movapd  %xmm1, %xmm8
        mulsd   .Ltwo(%rip), %xmm8
        movapd  %xmm0, %xmm5
        subsd   %xmm8, %xmm5
        addsd   %xmm2, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .Lc1312(%rip), %xmm5
        movapd  %xmm1, %xmm8
        mulsd   .Lfour(%rip), %xmm8
        movapd  %xmm0, %xmm9
        subsd   %xmm8, %xmm9
        movapd  %xmm2, %xmm8
        mulsd   .Lthree(%rip), %xmm8
        addsd   %xmm8, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   .Lquart(%rip), %xmm9
        addsd   %xmm9, %xmm5
        # b2
        movapd  %xmm2, %xmm8
        mulsd   .Ltwo(%rip), %xmm8
        movapd  %xmm1, %xmm6
        subsd   %xmm8, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .Lc1312(%rip), %xmm6
        movapd  %xmm1, %xmm9
        subsd   %xmm3, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   .Lquart(%rip), %xmm9
        addsd   %xmm9, %xmm6
        # b3
        movapd  %xmm3, %xmm8
        mulsd   .Ltwo(%rip), %xmm8
        movapd  %xmm2, %xmm7
        subsd   %xmm8, %xmm7
        addsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .Lc1312(%rip), %xmm7
        movapd  %xmm2, %xmm9
        mulsd   .Lthree(%rip), %xmm9
        movapd  %xmm3, %xmm8
        mulsd   .Lfour(%rip), %xmm8
        subsd   %xmm8, %xmm9
        addsd   %xmm4, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   .Lquart(%rip), %xmm9
        addsd   %xmm9, %xmm7
        # tau, ck
        movapd  %xmm5, %xmm8
        subsd   %xmm7, %xmm8
        andpd   .Labs(%rip), %xmm8
        addsd   .Leps36(%rip), %xmm5
        movapd  %xmm8, %xmm9
        divsd   %xmm5, %xmm9
        addsd   .Lone(%rip), %xmm9      # c1
        addsd   .Leps36(%rip), %xmm6
        movapd  %xmm8, %xmm10
        divsd   %xmm6, %xmm10
        addsd   .Lone(%rip), %xmm10     # c2
        addsd   .Leps36(%rip), %xmm7
        movapd  %xmm8, %xmm11
        divsd   %xmm7, %xmm11
        addsd   .Lone(%rip), %xmm11     # c3

        # right weights
        movsd   .Lc01(%rip), %xmm5
        mulsd   %xmm9, %xmm5
        movsd   .Lc06(%rip), %xmm6
        mulsd   %xmm10, %xmm6
        movsd   .Lc03(%rip), %xmm7
        mulsd   %xmm11, %xmm7
        movapd  %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8
        divsd   %xmm8, %xmm5
        divsd   %xmm8, %xmm6
        divsd   %xmm8, %xmm7
        # R1
        movapd  %xmm0, %xmm12
        mulsd   .Ltwo(%rip), %xmm12
        movapd  %xmm1, %xmm13
        mulsd   .Lseven(%rip), %xmm13
        subsd   %xmm13, %xmm12
        movapd  %xmm2, %xmm13
        mulsd   .Leleven(%rip), %xmm13
        addsd   %xmm13, %xmm12
        divsd   .Lsix(%rip), %xmm12
        mulsd   %xmm12, %xmm5
        # R2
        movapd  %xmm2, %xmm12
        mulsd   .Lfive(%rip), %xmm12
        subsd   %xmm1, %xmm12
        movapd  %xmm3, %xmm13
        mulsd   .Ltwo(%rip), %xmm13
        addsd   %xmm13, %xmm12
        divsd   .Lsix(%rip), %xmm12
        mulsd   %xmm12, %xmm6
        # R3
        movapd  %xmm2, %xmm12
        mulsd   .Ltwo(%rip), %xmm12
        movapd  %xmm3, %xmm13
        mulsd   .Lfive(%rip), %xmm13
        addsd   %xmm13, %xmm12
        subsd   %xmm4, %xmm12
        divsd   .Lsix(%rip), %xmm12
        mulsd   %xmm12, %xmm7
        movapd  %xmm5, %xmm14
        addsd   %xmm6, %xmm14
        addsd   %xmm7, %xmm14           # r

        # left weights
        movsd   .Lc03(%rip), %xmm5
        mulsd   %xmm9, %xmm5
        movsd   .Lc06(%rip), %xmm6
        mulsd   %xmm10, %xmm6
        movsd   .Lc01(%rip), %xmm7
        mulsd   %xmm11, %xmm7
        movapd  %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8
        divsd   %xmm8, %xmm5
        divsd   %xmm8, %xmm6
        divsd   %xmm8, %xmm7
        # L1
        movapd  %xmm1, %xmm12
        mulsd   .Lfive(%rip), %xmm12
        subsd   %xmm0, %xmm12
        movapd  %xmm2, %xmm13
        mulsd   .Ltwo(%rip), %xmm13
        addsd   %xmm13, %xmm12
        divsd   .Lsix(%rip), %xmm12
        mulsd   %xmm12, %xmm5
        # L2
        movapd  %xmm1, %xmm12
        mulsd   .Ltwo(%rip), %xmm12
        movapd  %xmm2, %xmm13
        mulsd   .Lfive(%rip), %xmm13
        addsd   %xmm13, %xmm12
        subsd   %xmm3, %xmm12
        divsd   .Lsix(%rip), %xmm12
        mulsd   %xmm12, %xmm6
        # L3
        movapd  %xmm2, %xmm12
        mulsd   .Leleven(%rip), %xmm12
        movapd  %xmm3, %xmm13
        mulsd   .Lseven(%rip), %xmm13
        subsd   %xmm13, %xmm12
        movapd  %xmm4, %xmm13
        mulsd   .Ltwo(%rip), %xmm13
        addsd   %xmm13, %xmm12
        divsd   .Lsix(%rip), %xmm12
        mulsd   %xmm12, %xmm7
        movapd  %xmm5, %xmm15
        addsd   %xmm6, %xmm15
        addsd   %xmm7, %xmm15           # l

        # flatten
        movsd   40(%rsp), %xmm12
        mulsd   %xmm2, %xmm12
        mulsd   32(%rsp), %xmm15
        addsd   %xmm12, %xmm15
        mulsd   32(%rsp), %xmm14
        addsd   %xmm12, %xmm14
        # monotonicity
        movapd  %xmm14, %xmm12
        subsd   %xmm2, %xmm12
        movapd  %xmm2, %xmm13
        subsd   %xmm15, %xmm13
        mulsd   %xmm13, %xmm12
        xorpd   %xmm13, %xmm13
        ucomisd %xmm12, %xmm13
        jb      .Lkeep
        movapd  %xmm2, %xmm14
        movapd  %xmm2, %xmm15
.Lkeep:
        movsd   %xmm15, (%r15,%rax)
        movsd   %xmm14, (%r14,%rax)
        addq    $8, %rax
        cmpq    $56, %rax
        jne     .Lk

        # floors
        movsd   8(%rsp), %xmm0
        movsd   (%r15), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, (%r15)
        movsd   (%r14), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, (%r14)
        movsd   16(%rsp), %xmm0
        movsd   32(%r15), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 32(%r15)
        movsd   32(%r14), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 32(%r14)

        testq   %rbx, %rbx
        js      .Lnext

        # ---------- Riemann flux, face f = rbx, L=r13, R=r15 ----------
        movsd   (%r13), %xmm0
        minsd   (%r15), %xmm0
        minsd   32(%r13), %xmm0
        minsd   32(%r15), %xmm0
        ucomisd 0(%rsp), %xmm0
        jae     .Lnotiny
        xorpd   %xmm0, %xmm0
        movupd  %xmm0, 392(%rsp)
        movupd  %xmm0, 408(%rsp)
        movsd   %xmm0, 424(%rsp)
        jmp     .Lvisc
.Lnotiny:
        CONS    %r13, 232
        FLX     %r13, 312
        CONS    %r15, 272
        FLX     %r15, 352

        movsd   40(%r13), %xmm0
        mulsd   32(%r13), %xmm0
        divsd   (%r13), %xmm0
        sqrtsd  %xmm0, %xmm0            # cL
        movsd   40(%r15), %xmm1
        mulsd   32(%r15), %xmm1
        divsd   (%r15), %xmm1
        sqrtsd  %xmm1, %xmm1            # cR
        movsd   8(%r13), %xmm2          # uL
        movsd   8(%r15), %xmm3          # uR
        movapd  %xmm2, %xmm4
        subsd   %xmm0, %xmm4
        movapd  %xmm3, %xmm5
        subsd   %xmm1, %xmm5
        minsd   %xmm5, %xmm4            # SL
        movapd  %xmm2, %xmm6
        addsd   %xmm0, %xmm6
        movapd  %xmm3, %xmm7
        addsd   %xmm1, %xmm7
        maxsd   %xmm7, %xmm6            # SR

        xorpd   %xmm8, %xmm8
        testq   %rcx, %rcx
        jz      .Lhllc
        movq    (%rdx,%rbx,8), %r10
        orq     8(%rdx,%rbx,8), %r10
        jz      .Lhllc

        # HLL
        ucomisd %xmm8, %xmm4
        ja      .LuseFL
        ucomisd %xmm6, %xmm8
        ja      .LuseFR
        movapd  %xmm6, %xmm9
        subsd   %xmm4, %xmm9            # SR-SL
        movapd  %xmm6, %xmm10
        mulsd   %xmm4, %xmm10           # SR*SL
        xorl    %eax, %eax
.Lhll:
        movsd   312(%rsp,%rax), %xmm11
        mulsd   %xmm6, %xmm11
        movsd   352(%rsp,%rax), %xmm12
        mulsd   %xmm4, %xmm12
        subsd   %xmm12, %xmm11
        movsd   272(%rsp,%rax), %xmm12
        subsd   232(%rsp,%rax), %xmm12
        movapd  %xmm10, %xmm13
        mulsd   %xmm12, %xmm13
        addsd   %xmm13, %xmm11
        divsd   %xmm9, %xmm11
        movsd   %xmm11, 392(%rsp,%rax)
        addq    $8, %rax
        cmpq    $40, %rax
        jne     .Lhll
        jmp     .Lvisc

.Lhllc:
        ucomisd %xmm8, %xmm4
        jae     .LuseFL
        ucomisd %xmm6, %xmm8
        ja      .LuseFR
        movapd  %xmm4, %xmm9
        subsd   %xmm2, %xmm9
        mulsd   (%r13), %xmm9           # lm
        movapd  %xmm6, %xmm10
        subsd   %xmm3, %xmm10
        mulsd   (%r15), %xmm10          # rm
        movapd  %xmm10, %xmm11
        mulsd   %xmm3, %xmm11
        movapd  %xmm9, %xmm12
        mulsd   %xmm2, %xmm12
        subsd   %xmm12, %xmm11
        addsd   32(%r13), %xmm11
        subsd   32(%r15), %xmm11
        movapd  %xmm10, %xmm12
        subsd   %xmm9, %xmm12
        divsd   %xmm12, %xmm11          # qs
        movapd  %xmm11, %xmm12
        subsd   %xmm2, %xmm12
        mulsd   %xmm9, %xmm12
        addsd   32(%r13), %xmm12        # ps

        leaq    232(%rsp), %r11
        leaq    312(%rsp), %rbp
        movq    %r13, %r10
        movapd  %xmm4, %xmm13
        ucomisd %xmm8, %xmm11
        jae     .Lkl
        leaq    272(%rsp), %r11
        leaq    352(%rsp), %rbp
        movq    %r15, %r10
        movapd  %xmm6, %xmm13
.Lkl:
        movapd  %xmm13, %xmm14
        subsd   8(%r10), %xmm14         # nk
        movapd  %xmm13, %xmm15
        subsd   %xmm11, %xmm15          # dk
        movsd   (%r10), %xmm0
        mulsd   %xmm14, %xmm0
        divsd   %xmm15, %xmm0           # Us0
        movapd  %xmm0, %xmm1
        mulsd   %xmm11, %xmm1           # Us1
        movsd   16(%r11), %xmm2
        mulsd   %xmm14, %xmm2
        divsd   %xmm15, %xmm2           # Us2
        movsd   24(%r11), %xmm3
        mulsd   %xmm14, %xmm3
        divsd   %xmm15, %xmm3           # Us3
        movsd   32(%r11), %xmm5
        mulsd   %xmm14, %xmm5
        movapd  %xmm12, %xmm7
        mulsd   %xmm11, %xmm7
        addsd   %xmm7, %xmm5
        movsd   32(%r10), %xmm7
        mulsd   8(%r10), %xmm7
        subsd   %xmm7, %xmm5
        divsd   %xmm15, %xmm5           # Us4
        HC      %xmm0, 0
        HC      %xmm1, 8
        HC      %xmm2, 16
        HC      %xmm3, 24
        HC      %xmm5, 32
        jmp     .Lvisc

.LuseFL:
        movupd  312(%rsp), %xmm0
        movupd  %xmm0, 392(%rsp)
        movupd  328(%rsp), %xmm0
        movupd  %xmm0, 408(%rsp)
        movsd   344(%rsp), %xmm0
        movsd   %xmm0, 424(%rsp)
        jmp     .Lvisc
.LuseFR:
        movupd  352(%rsp), %xmm0
        movupd  %xmm0, 392(%rsp)
        movupd  368(%rsp), %xmm0
        movupd  %xmm0, 408(%rsp)
        movsd   384(%rsp), %xmm0
        movsd   %xmm0, 424(%rsp)

.Lvisc:
        # ---------- artificial viscosity ----------
        xorpd   %xmm8, %xmm8
        movsd   24(%rsp), %xmm9
        ucomisd %xmm8, %xmm9
        jne     .Ldovisc
        jp      .Ldovisc
        jmp     .Lstore
.Ldovisc:
        leaq    -56(%r12), %r10
        CONS    %r10, 232
        CONS    %r12, 272
        movsd   8-56(%r12), %xmm9
        subsd   8(%r12), %xmm9
        xorpd   %xmm8, %xmm8
        maxsd   %xmm8, %xmm9
        mulsd   24(%rsp), %xmm9         # nu
        xorl    %eax, %eax
.Lvl:
        movsd   232(%rsp,%rax), %xmm10
        subsd   272(%rsp,%rax), %xmm10
        mulsd   %xmm9, %xmm10
        movsd   392(%rsp,%rax), %xmm11
        addsd   %xmm10, %xmm11
        movsd   %xmm11, 392(%rsp,%rax)
        addq    $8, %rax
        cmpq    $40, %rax
        jne     .Lvl

.Lstore:
        leaq    (%rbx,%rbx,4), %rax
        leaq    (%r8,%rax,8), %rax
        movupd  392(%rsp), %xmm0
        movupd  %xmm0, (%rax)
        movupd  408(%rsp), %xmm0
        movupd  %xmm0, 16(%rax)
        movsd   424(%rsp), %xmm0
        movsd   %xmm0, 32(%rax)

.Lnext:
        xchgq   %r13, %r14
        addq    $56, %r12
        incq    %rbx
        cmpq    %rdi, %rbx
        jle     .Lcell

        addq    $472, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   ni_faceflux, .-ni_faceflux

        .section .note.GNU-stack,"",@progbits
