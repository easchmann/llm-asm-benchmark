# ni_faceflux - x86-64 SysV, GNU as, AT&T syntax
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres,
#                  double cvisc, double *flux)

        .section .rodata
        .align 16
.LABS:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LC1:   .double 1.0
.LC2:   .double 2.0
.LC3:   .double 3.0
.LC4:   .double 4.0
.LC5:   .double 5.0
.LC6:   .double 6.0
.LC7:   .double 7.0
.LC11:  .double 11.0
.LC1312:.double 1.0833333333333333
.LC025: .double 0.25
.LC05:  .double 0.5
.LC01:  .double 0.1
.LC03:  .double 0.3
.LC06:  .double 0.6
.LC085: .double 0.85
.LC075: .double 0.75
.LC010: .double 0.10
.LEPS99:.double 1e-99
.LEPS36:.double 1e-36

# stack layout (offsets from %rsp)
#   0   L[7]   (left state of current cell)
#   64  R[7]   (right state of current cell)
#   128 PR[7]  (right state of previous cell)
#   192 UL[5], 240 FL[5], 288 UR[5], 336 FR[5]
#   384 tiny, 392 smalldens, 400 smallpres, 408 cvisc, 416 flat
#   448 CA[5], 496 CB[5]

.macro CONS disp, reg, dst
        movsd   \disp(\reg), %xmm0
        movsd   \disp+8(\reg), %xmm1
        movsd   \disp+16(\reg), %xmm2
        movsd   \disp+24(\reg), %xmm3
        movsd   \disp+48(\reg), %xmm5
        movsd   %xmm0, \dst(%rsp)
        movapd  %xmm0, %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, \dst+8(%rsp)
        movapd  %xmm0, %xmm7
        mulsd   %xmm2, %xmm7
        movsd   %xmm7, \dst+16(%rsp)
        movapd  %xmm0, %xmm8
        mulsd   %xmm3, %xmm8
        movsd   %xmm8, \dst+24(%rsp)
        movapd  %xmm1, %xmm9
        mulsd   %xmm1, %xmm9
        movapd  %xmm2, %xmm10
        mulsd   %xmm2, %xmm10
        addsd   %xmm10, %xmm9
        movapd  %xmm3, %xmm10
        mulsd   %xmm3, %xmm10
        addsd   %xmm10, %xmm9
        movsd   .LC05(%rip), %xmm10
        mulsd   %xmm0, %xmm10
        mulsd   %xmm9, %xmm10
        addsd   %xmm5, %xmm10
        movsd   %xmm10, \dst+32(%rsp)
.endm

.macro UF disp, reg, uoff, foff
        CONS    \disp, \reg, \uoff
        movsd   \disp+32(\reg), %xmm4
        movsd   %xmm6, \foff(%rsp)
        mulsd   %xmm1, %xmm6
        addsd   %xmm4, %xmm6
        movsd   %xmm6, \foff+8(%rsp)
        mulsd   %xmm1, %xmm7
        movsd   %xmm7, \foff+16(%rsp)
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, \foff+24(%rsp)
        addsd   %xmm4, %xmm10
        mulsd   %xmm1, %xmm10
        movsd   %xmm10, \foff+32(%rsp)
.endm

        .text
        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $552, %rsp

        movsd   %xmm0, 384(%rsp)
        movsd   %xmm1, 392(%rsp)
        movsd   %xmm2, 400(%rsp)
        movsd   %xmm3, 408(%rsp)
        movq    %rdi, %rbx              # n
        movq    %rdx, %rbp              # shock
        movq    %rcx, %r14              # hybrid
        movq    %r8, %r15               # flux pointer
        leaq    112(%rsi), %r13         # cell -1
        movq    $-1, %r12               # c

.Lcell:
        # ---------- flattening ----------
        movsd   88(%r13), %xmm0
        subsd   -24(%r13), %xmm0
        andpd   .LABS(%rip), %xmm0      # d1
        movsd   144(%r13), %xmm1
        subsd   -80(%r13), %xmm1
        andpd   .LABS(%rip), %xmm1      # d2
        maxsd   .LEPS99(%rip), %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2            # b
        movsd   40(%r13), %xmm3
        mulsd   32(%r13), %xmm3
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4            # z
        movsd   .LC085(%rip), %xmm5
        subsd   %xmm2, %xmm5
        divsd   .LC010(%rip), %xmm5
        minsd   .LC1(%rip), %xmm5
        xorpd   %xmm7, %xmm7
        maxsd   %xmm7, %xmm5            # a
        movsd   .LC1(%rip), %xmm6       # g
        movsd   64(%r13), %xmm7
        ucomisd 8(%r13), %xmm7
        jae     .Lgdone
        movsd   .LC075(%rip), %xmm6
        subsd   %xmm4, %xmm6
        divsd   .LC05(%rip), %xmm6
        minsd   .LC1(%rip), %xmm6
        maxsd   %xmm5, %xmm6
.Lgdone:
        minsd   .LC1(%rip), %xmm6
        movsd   %xmm6, 416(%rsp)

        # ---------- reconstruction ----------
        movq    %r13, %rax
        movq    %rsp, %r10
        movl    $7, %r11d
.Lkloop:
        movsd   -112(%rax), %xmm0
        movsd   -56(%rax), %xmm1
        movsd   (%rax), %xmm2
        movsd   56(%rax), %xmm3
        movsd   112(%rax), %xmm4
        # R1
        movapd  %xmm0, %xmm5
        mulsd   .LC2(%rip), %xmm5
        movapd  %xmm1, %xmm6
        mulsd   .LC7(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movapd  %xmm2, %xmm6
        mulsd   .LC11(%rip), %xmm6
        addsd   %xmm6, %xmm5
        divsd   .LC6(%rip), %xmm5
        # R2
        movapd  %xmm2, %xmm6
        mulsd   .LC5(%rip), %xmm6
        subsd   %xmm1, %xmm6
        movapd  %xmm3, %xmm7
        mulsd   .LC2(%rip), %xmm7
        addsd   %xmm7, %xmm6
        divsd   .LC6(%rip), %xmm6
        # R3
        movapd  %xmm2, %xmm7
        mulsd   .LC2(%rip), %xmm7
        movapd  %xmm3, %xmm8
        mulsd   .LC5(%rip), %xmm8
        addsd   %xmm8, %xmm7
        subsd   %xmm4, %xmm7
        divsd   .LC6(%rip), %xmm7
        # L1
        movapd  %xmm1, %xmm8
        mulsd   .LC5(%rip), %xmm8
        subsd   %xmm0, %xmm8
        movapd  %xmm2, %xmm9
        mulsd   .LC2(%rip), %xmm9
        addsd   %xmm9, %xmm8
        divsd   .LC6(%rip), %xmm8
        # L2
        movapd  %xmm1, %xmm9
        mulsd   .LC2(%rip), %xmm9
        movapd  %xmm2, %xmm10
        mulsd   .LC5(%rip), %xmm10
        addsd   %xmm10, %xmm9
        subsd   %xmm3, %xmm9
        divsd   .LC6(%rip), %xmm9
        # L3
        movapd  %xmm2, %xmm10
        mulsd   .LC11(%rip), %xmm10
        movapd  %xmm3, %xmm11
        mulsd   .LC7(%rip), %xmm11
        subsd   %xmm11, %xmm10
        movapd  %xmm4, %xmm11
        mulsd   .LC2(%rip), %xmm11
        addsd   %xmm11, %xmm10
        divsd   .LC6(%rip), %xmm10
        # b1
        movapd  %xmm1, %xmm11
        mulsd   .LC2(%rip), %xmm11
        movapd  %xmm0, %xmm12
        subsd   %xmm11, %xmm12
        addsd   %xmm2, %xmm12
        mulsd   %xmm12, %xmm12
        mulsd   .LC1312(%rip), %xmm12
        movapd  %xmm1, %xmm13
        mulsd   .LC4(%rip), %xmm13
        movapd  %xmm0, %xmm14
        subsd   %xmm13, %xmm14
        movapd  %xmm2, %xmm13
        mulsd   .LC3(%rip), %xmm13
        addsd   %xmm13, %xmm14
        mulsd   %xmm14, %xmm14
        mulsd   .LC025(%rip), %xmm14
        addsd   %xmm14, %xmm12          # b1
        # b2
        movapd  %xmm2, %xmm13
        mulsd   .LC2(%rip), %xmm13
        movapd  %xmm1, %xmm14
        subsd   %xmm13, %xmm14
        addsd   %xmm3, %xmm14
        mulsd   %xmm14, %xmm14
        mulsd   .LC1312(%rip), %xmm14
        movapd  %xmm1, %xmm13
        subsd   %xmm3, %xmm13
        mulsd   %xmm13, %xmm13
        mulsd   .LC025(%rip), %xmm13
        addsd   %xmm14, %xmm13          # b2
        # b3
        movapd  %xmm3, %xmm14
        mulsd   .LC2(%rip), %xmm14
        movapd  %xmm2, %xmm15
        subsd   %xmm14, %xmm15
        addsd   %xmm4, %xmm15
        mulsd   %xmm15, %xmm15
        mulsd   .LC1312(%rip), %xmm15
        movapd  %xmm2, %xmm14
        mulsd   .LC3(%rip), %xmm14
        movapd  %xmm3, %xmm0
        mulsd   .LC4(%rip), %xmm0
        subsd   %xmm0, %xmm14
        addsd   %xmm4, %xmm14
        mulsd   %xmm14, %xmm14
        mulsd   .LC025(%rip), %xmm14
        addsd   %xmm15, %xmm14          # b3
        # tau
        movapd  %xmm12, %xmm0
        subsd   %xmm14, %xmm0
        andpd   .LABS(%rip), %xmm0
        # c1,c2,c3
        addsd   .LEPS36(%rip), %xmm12
        movapd  %xmm0, %xmm1
        divsd   %xmm12, %xmm1
        addsd   .LC1(%rip), %xmm1
        addsd   .LEPS36(%rip), %xmm13
        movapd  %xmm0, %xmm3
        divsd   %xmm13, %xmm3
        addsd   .LC1(%rip), %xmm3
        addsd   .LEPS36(%rip), %xmm14
        movapd  %xmm0, %xmm4
        divsd   %xmm14, %xmm4
        addsd   .LC1(%rip), %xmm4
        # right weights
        movsd   .LC01(%rip), %xmm12
        mulsd   %xmm1, %xmm12
        movsd   .LC06(%rip), %xmm13
        mulsd   %xmm3, %xmm13
        movsd   .LC03(%rip), %xmm14
        mulsd   %xmm4, %xmm14
        movapd  %xmm12, %xmm15
        addsd   %xmm13, %xmm15
        addsd   %xmm14, %xmm15
        divsd   %xmm15, %xmm12
        divsd   %xmm15, %xmm13
        divsd   %xmm15, %xmm14
        mulsd   %xmm5, %xmm12
        mulsd   %xmm6, %xmm13
        addsd   %xmm13, %xmm12
        mulsd   %xmm7, %xmm14
        addsd   %xmm14, %xmm12          # r
        # left weights
        movsd   .LC03(%rip), %xmm13
        mulsd   %xmm1, %xmm13
        movsd   .LC06(%rip), %xmm14
        mulsd   %xmm3, %xmm14
        movsd   .LC01(%rip), %xmm15
        mulsd   %xmm4, %xmm15
        movapd  %xmm13, %xmm0
        addsd   %xmm14, %xmm0
        addsd   %xmm15, %xmm0
        divsd   %xmm0, %xmm13
        divsd   %xmm0, %xmm14
        divsd   %xmm0, %xmm15
        mulsd   %xmm8, %xmm13
        mulsd   %xmm9, %xmm14
        addsd   %xmm14, %xmm13
        mulsd   %xmm10, %xmm15
        addsd   %xmm15, %xmm13          # l
        # flattening blend
        movsd   416(%rsp), %xmm0
        movsd   .LC1(%rip), %xmm1
        subsd   %xmm0, %xmm1
        mulsd   %xmm2, %xmm1            # (1-flat)*s2
        mulsd   %xmm0, %xmm13
        addsd   %xmm1, %xmm13
        mulsd   %xmm0, %xmm12
        addsd   %xmm1, %xmm12
        # monotonicity check
        movapd  %xmm12, %xmm4
        subsd   %xmm2, %xmm4
        movapd  %xmm2, %xmm5
        subsd   %xmm13, %xmm5
        mulsd   %xmm5, %xmm4
        xorpd   %xmm6, %xmm6
        ucomisd %xmm4, %xmm6
        jb      .Lkstore
        movapd  %xmm2, %xmm12
        movapd  %xmm2, %xmm13
.Lkstore:
        movsd   %xmm13, (%r10)
        movsd   %xmm12, 64(%r10)
        addq    $8, %rax
        addq    $8, %r10
        decl    %r11d
        jnz     .Lkloop

        # clamp
        movsd   392(%rsp), %xmm0
        movsd   (%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, (%rsp)
        movsd   64(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 64(%rsp)
        movsd   400(%rsp), %xmm0
        movsd   32(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 32(%rsp)
        movsd   96(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 96(%rsp)

        testq   %r12, %r12
        js      .Lcopy

        # ---------- Riemann flux for face f = c ----------
        # L = PR at 128(%rsp), R = L at 0(%rsp)
        movsd   384(%rsp), %xmm0
        movsd   128(%rsp), %xmm1
        ucomisd %xmm0, %xmm1
        jb      .Lzero
        movsd   (%rsp), %xmm1
        ucomisd %xmm0, %xmm1
        jb      .Lzero
        movsd   160(%rsp), %xmm1
        ucomisd %xmm0, %xmm1
        jb      .Lzero
        movsd   32(%rsp), %xmm1
        ucomisd %xmm0, %xmm1
        jb      .Lzero

        UF      128, %rsp, 192, 240
        UF      0, %rsp, 288, 336

        movsd   168(%rsp), %xmm0
        mulsd   160(%rsp), %xmm0
        divsd   128(%rsp), %xmm0
        sqrtsd  %xmm0, %xmm0            # cL
        movsd   40(%rsp), %xmm1
        mulsd   32(%rsp), %xmm1
        divsd   (%rsp), %xmm1
        sqrtsd  %xmm1, %xmm1            # cR
        movsd   136(%rsp), %xmm14
        subsd   %xmm0, %xmm14
        movsd   8(%rsp), %xmm3
        subsd   %xmm1, %xmm3
        minsd   %xmm3, %xmm14           # SL
        movsd   136(%rsp), %xmm15
        addsd   %xmm0, %xmm15
        movsd   8(%rsp), %xmm5
        addsd   %xmm1, %xmm5
        maxsd   %xmm5, %xmm15           # SR

        testq   %r14, %r14
        jz      .Lhllc
        cmpq    $0, (%rbp,%r12,8)
        jne     .Lhll
        cmpq    $0, 8(%rbp,%r12,8)
        jne     .Lhll
        jmp     .Lhllc

.Lhll:
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm14
        ja      .LcopyFL
        ucomisd %xmm0, %xmm15
        jb      .LcopyFR
        movapd  %xmm15, %xmm13
        subsd   %xmm14, %xmm13
        movapd  %xmm15, %xmm12
        mulsd   %xmm14, %xmm12
        xorl    %r10d, %r10d
.Lhllloop:
        movsd   240(%rsp,%r10), %xmm0
        mulsd   %xmm15, %xmm0
        movsd   336(%rsp,%r10), %xmm1
        mulsd   %xmm14, %xmm1
        subsd   %xmm1, %xmm0
        movsd   288(%rsp,%r10), %xmm2
        subsd   192(%rsp,%r10), %xmm2
        mulsd   %xmm12, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm13, %xmm0
        movsd   %xmm0, (%r15,%r10)
        addq    $8, %r10
        cmpq    $40, %r10
        jne     .Lhllloop
        jmp     .Lvisc

.LcopyFL:
        xorl    %r10d, %r10d
.LcFL:
        movsd   240(%rsp,%r10), %xmm0
        movsd   %xmm0, (%r15,%r10)
        addq    $8, %r10
        cmpq    $40, %r10
        jne     .LcFL
        jmp     .Lvisc

.LcopyFR:
        xorl    %r10d, %r10d
.LcFR:
        movsd   336(%rsp,%r10), %xmm0
        movsd   %xmm0, (%r15,%r10)
        addq    $8, %r10
        cmpq    $40, %r10
        jne     .LcFR
        jmp     .Lvisc

.Lhllc:
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm14
        jae     .LcopyFL
        ucomisd %xmm0, %xmm15
        jb      .LcopyFR
        movapd  %xmm14, %xmm0
        subsd   136(%rsp), %xmm0
        mulsd   128(%rsp), %xmm0        # lm
        movapd  %xmm15, %xmm1
        subsd   8(%rsp), %xmm1
        mulsd   (%rsp), %xmm1           # rm
        movapd  %xmm1, %xmm2
        mulsd   8(%rsp), %xmm2
        movapd  %xmm0, %xmm3
        mulsd   136(%rsp), %xmm3
        subsd   %xmm3, %xmm2
        addsd   160(%rsp), %xmm2
        subsd   32(%rsp), %xmm2
        movapd  %xmm1, %xmm3
        subsd   %xmm0, %xmm3
        divsd   %xmm3, %xmm2            # qs
        movapd  %xmm2, %xmm4
        subsd   136(%rsp), %xmm4
        mulsd   %xmm0, %xmm4
        addsd   160(%rsp), %xmm4        # ps
        xorpd   %xmm5, %xmm5
        ucomisd %xmm5, %xmm2
        jae     .LKleft
        leaq    0(%rsp), %rax
        leaq    288(%rsp), %rcx
        leaq    336(%rsp), %rdx
        movapd  %xmm15, %xmm6
        jmp     .LKdone
.LKleft:
        leaq    128(%rsp), %rax
        leaq    192(%rsp), %rcx
        leaq    240(%rsp), %rdx
        movapd  %xmm14, %xmm6
.LKdone:
        movapd  %xmm6, %xmm7
        subsd   8(%rax), %xmm7          # nk
        movapd  %xmm6, %xmm8
        subsd   %xmm2, %xmm8            # dk
        movsd   (%rax), %xmm9
        mulsd   %xmm7, %xmm9
        divsd   %xmm8, %xmm9            # Us0
        movapd  %xmm9, %xmm10
        mulsd   %xmm2, %xmm10           # Us1
        movsd   16(%rcx), %xmm11
        mulsd   %xmm7, %xmm11
        divsd   %xmm8, %xmm11           # Us2
        movsd   24(%rcx), %xmm12
        mulsd   %xmm7, %xmm12
        divsd   %xmm8, %xmm12           # Us3
        movsd   32(%rcx), %xmm13
        mulsd   %xmm7, %xmm13
        movapd  %xmm4, %xmm0
        mulsd   %xmm2, %xmm0
        addsd   %xmm0, %xmm13
        movsd   32(%rax), %xmm0
        mulsd   8(%rax), %xmm0
        subsd   %xmm0, %xmm13
        divsd   %xmm8, %xmm13           # Us4

        subsd   (%rcx), %xmm9
        mulsd   %xmm6, %xmm9
        addsd   (%rdx), %xmm9
        movsd   %xmm9, (%r15)
        subsd   8(%rcx), %xmm10
        mulsd   %xmm6, %xmm10
        addsd   8(%rdx), %xmm10
        movsd   %xmm10, 8(%r15)
        subsd   16(%rcx), %xmm11
        mulsd   %xmm6, %xmm11
        addsd   16(%rdx), %xmm11
        movsd   %xmm11, 16(%r15)
        subsd   24(%rcx), %xmm12
        mulsd   %xmm6, %xmm12
        addsd   24(%rdx), %xmm12
        movsd   %xmm12, 24(%r15)
        subsd   32(%rcx), %xmm13
        mulsd   %xmm6, %xmm13
        addsd   32(%rdx), %xmm13
        movsd   %xmm13, 32(%r15)
        jmp     .Lvisc

.Lzero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, (%r15)
        movsd   %xmm0, 8(%r15)
        movsd   %xmm0, 16(%r15)
        movsd   %xmm0, 24(%r15)
        movsd   %xmm0, 32(%r15)

.Lvisc:
        movsd   408(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jne     .Ldovisc
        jp      .Ldovisc
        jmp     .Lfacedone
.Ldovisc:
        CONS    -56, %r13, 448
        CONS    0, %r13, 496
        movsd   -48(%r13), %xmm11
        subsd   8(%r13), %xmm11
        xorpd   %xmm12, %xmm12
        maxsd   %xmm12, %xmm11
        mulsd   408(%rsp), %xmm11       # nu
        xorl    %r10d, %r10d
.Lvloop:
        movsd   448(%rsp,%r10), %xmm0
        subsd   496(%rsp,%r10), %xmm0
        mulsd   %xmm11, %xmm0
        addsd   (%r15,%r10), %xmm0
        movsd   %xmm0, (%r15,%r10)
        addq    $8, %r10
        cmpq    $40, %r10
        jne     .Lvloop

.Lfacedone:
        addq    $40, %r15

.Lcopy:
        movsd   64(%rsp), %xmm0
        movsd   %xmm0, 128(%rsp)
        movsd   72(%rsp), %xmm0
        movsd   %xmm0, 136(%rsp)
        movsd   80(%rsp), %xmm0
        movsd   %xmm0, 144(%rsp)
        movsd   88(%rsp), %xmm0
        movsd   %xmm0, 152(%rsp)
        movsd   96(%rsp), %xmm0
        movsd   %xmm0, 160(%rsp)
        movsd   104(%rsp), %xmm0
        movsd   %xmm0, 168(%rsp)
        movsd   112(%rsp), %xmm0
        movsd   %xmm0, 176(%rsp)

        incq    %r12
        addq    $56, %r13
        cmpq    %rbx, %r12
        jle     .Lcell

        addq    $552, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   ni_faceflux, .-ni_faceflux
        .section .note.GNU-stack,"",@progbits
