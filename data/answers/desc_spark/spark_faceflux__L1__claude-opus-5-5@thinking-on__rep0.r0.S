# spark_faceflux - x86-64 SysV, GNU as, AT&T syntax

        .section .rodata
        .align 16
ABSM:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
ONE:    .double 1.0
HALF:   .double 0.5
ZERO:   .double 0.0
K085:   .double 0.85
K075:   .double 0.75
K099:   .double 1e-99
K036:   .double 1e-36
K13:    .double 13.0
K12:    .double 12.0
K3:     .double 3.0
K4:     .double 4.0
K5:     .double 5.0
K6:     .double 6.0
K7:     .double 7.0
K11:    .double 11.0
KQ:     .double 0.25
K01:    .double 0.1
K06:    .double 0.6
K03:    .double 0.3

# frame layout (offsets from %rbp)
# -48 tiny, -56 smalldens, -64 smallpres, -72 cvisc, -80 flat
# -88 13/12, -96 (0.85-0.75), -104 hybrid, -112 SL, -120 SR
# PR -192 (7), CL -256 (7), CR -320 (7)
# F -360 (5), UL -400, UR -440, FL -480, FR -520

        .macro FLATJ jo
        movsd   88+\jo(%rbx), %xmm0
        subsd   -24+\jo(%rbx), %xmm0
        andpd   ABSM(%rip), %xmm0
        movsd   144+\jo(%rbx), %xmm1
        subsd   -80+\jo(%rbx), %xmm1
        andpd   ABSM(%rip), %xmm1
        maxsd   K099(%rip), %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2
        movsd   40+\jo(%rbx), %xmm3
        mulsd   32+\jo(%rbx), %xmm3
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4
        movsd   K085(%rip), %xmm5
        subsd   %xmm2, %xmm5
        divsd   -96(%rbp), %xmm5
        minsd   ONE(%rip), %xmm5
        maxsd   ZERO(%rip), %xmm5
        movsd   64+\jo(%rbx), %xmm6
        ucomisd -48+\jo(%rbx), %xmm6
        jb      1f
        movsd   ONE(%rip), %xmm5
        jmp     2f
1:
        movsd   K075(%rip), %xmm7
        subsd   %xmm4, %xmm7
        divsd   HALF(%rip), %xmm7
        minsd   ONE(%rip), %xmm7
        maxsd   %xmm7, %xmm5
2:
        minsd   %xmm5, %xmm14
        .endm

        .macro WENOK k
        movsd   8*\k-112(%rbx), %xmm0
        movsd   8*\k-56(%rbx), %xmm1
        movsd   8*\k(%rbx), %xmm2
        movsd   8*\k+56(%rbx), %xmm3
        movsd   8*\k+112(%rbx), %xmm4
        # b1
        movapd  %xmm1, %xmm8
        addsd   %xmm1, %xmm8
        movapd  %xmm0, %xmm5
        subsd   %xmm8, %xmm5
        addsd   %xmm2, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   -88(%rbp), %xmm5
        movsd   K4(%rip), %xmm8
        mulsd   %xmm1, %xmm8
        movapd  %xmm0, %xmm9
        subsd   %xmm8, %xmm9
        movsd   K3(%rip), %xmm8
        mulsd   %xmm2, %xmm8
        addsd   %xmm8, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   KQ(%rip), %xmm9
        addsd   %xmm9, %xmm5
        # b2
        movapd  %xmm2, %xmm8
        addsd   %xmm2, %xmm8
        movapd  %xmm1, %xmm6
        subsd   %xmm8, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   -88(%rbp), %xmm6
        movapd  %xmm1, %xmm9
        subsd   %xmm3, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   KQ(%rip), %xmm9
        addsd   %xmm9, %xmm6
        # b3
        movapd  %xmm3, %xmm8
        addsd   %xmm3, %xmm8
        movapd  %xmm2, %xmm7
        subsd   %xmm8, %xmm7
        addsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   -88(%rbp), %xmm7
        movsd   K3(%rip), %xmm9
        mulsd   %xmm2, %xmm9
        movsd   K4(%rip), %xmm8
        mulsd   %xmm3, %xmm8
        subsd   %xmm8, %xmm9
        addsd   %xmm4, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   KQ(%rip), %xmm9
        addsd   %xmm9, %xmm7
        # tau
        movapd  %xmm5, %xmm8
        subsd   %xmm7, %xmm8
        andpd   ABSM(%rip), %xmm8
        # c1,c2,c3
        addsd   K036(%rip), %xmm5
        movapd  %xmm8, %xmm9
        divsd   %xmm5, %xmm9
        movsd   ONE(%rip), %xmm5
        addsd   %xmm9, %xmm5
        addsd   K036(%rip), %xmm6
        movapd  %xmm8, %xmm9
        divsd   %xmm6, %xmm9
        movsd   ONE(%rip), %xmm6
        addsd   %xmm9, %xmm6
        addsd   K036(%rip), %xmm7
        movapd  %xmm8, %xmm9
        divsd   %xmm7, %xmm9
        movsd   ONE(%rip), %xmm7
        addsd   %xmm9, %xmm7
        # right polynomials
        movapd  %xmm0, %xmm10
        addsd   %xmm0, %xmm10
        movsd   K7(%rip), %xmm8
        mulsd   %xmm1, %xmm8
        subsd   %xmm8, %xmm10
        movsd   K11(%rip), %xmm8
        mulsd   %xmm2, %xmm8
        addsd   %xmm8, %xmm10
        movsd   K5(%rip), %xmm11
        mulsd   %xmm2, %xmm11
        subsd   %xmm1, %xmm11
        movapd  %xmm3, %xmm8
        addsd   %xmm3, %xmm8
        addsd   %xmm8, %xmm11
        movapd  %xmm2, %xmm12
        addsd   %xmm2, %xmm12
        movsd   K5(%rip), %xmm8
        mulsd   %xmm3, %xmm8
        addsd   %xmm8, %xmm12
        subsd   %xmm4, %xmm12
        # right weights
        movsd   K01(%rip), %xmm13
        mulsd   %xmm5, %xmm13
        movsd   K06(%rip), %xmm14
        mulsd   %xmm6, %xmm14
        movsd   K03(%rip), %xmm15
        mulsd   %xmm7, %xmm15
        movapd  %xmm13, %xmm8
        addsd   %xmm14, %xmm8
        addsd   %xmm15, %xmm8
        divsd   %xmm8, %xmm13
        divsd   %xmm8, %xmm14
        divsd   %xmm8, %xmm15
        mulsd   %xmm10, %xmm13
        divsd   K6(%rip), %xmm13
        mulsd   %xmm11, %xmm14
        divsd   K6(%rip), %xmm14
        mulsd   %xmm12, %xmm15
        divsd   K6(%rip), %xmm15
        addsd   %xmm14, %xmm13
        addsd   %xmm15, %xmm13
        # left polynomials
        movsd   K5(%rip), %xmm10
        mulsd   %xmm1, %xmm10
        subsd   %xmm0, %xmm10
        movapd  %xmm2, %xmm8
        addsd   %xmm2, %xmm8
        addsd   %xmm8, %xmm10
        movapd  %xmm1, %xmm11
        addsd   %xmm1, %xmm11
        movsd   K5(%rip), %xmm8
        mulsd   %xmm2, %xmm8
        addsd   %xmm8, %xmm11
        subsd   %xmm3, %xmm11
        movsd   K11(%rip), %xmm12
        mulsd   %xmm2, %xmm12
        movsd   K7(%rip), %xmm8
        mulsd   %xmm3, %xmm8
        subsd   %xmm8, %xmm12
        movapd  %xmm4, %xmm8
        addsd   %xmm4, %xmm8
        addsd   %xmm8, %xmm12
        # left weights
        movsd   K03(%rip), %xmm14
        mulsd   %xmm5, %xmm14
        movsd   K06(%rip), %xmm15
        mulsd   %xmm6, %xmm15
        movsd   K01(%rip), %xmm9
        mulsd   %xmm7, %xmm9
        movapd  %xmm14, %xmm8
        addsd   %xmm15, %xmm8
        addsd   %xmm9, %xmm8
        divsd   %xmm8, %xmm14
        divsd   %xmm8, %xmm15
        divsd   %xmm8, %xmm9
        mulsd   %xmm10, %xmm14
        divsd   K6(%rip), %xmm14
        mulsd   %xmm11, %xmm15
        divsd   K6(%rip), %xmm15
        mulsd   %xmm12, %xmm9
        divsd   K6(%rip), %xmm9
        addsd   %xmm15, %xmm14
        addsd   %xmm9, %xmm14
        # flattening
        movsd   -80(%rbp), %xmm8
        movsd   ONE(%rip), %xmm9
        subsd   %xmm8, %xmm9
        mulsd   %xmm2, %xmm9
        mulsd   %xmm8, %xmm13
        addsd   %xmm9, %xmm13
        mulsd   %xmm8, %xmm14
        addsd   %xmm9, %xmm14
        # monotonicity check
        movapd  %xmm13, %xmm10
        subsd   %xmm2, %xmm10
        movapd  %xmm2, %xmm11
        subsd   %xmm14, %xmm11
        mulsd   %xmm11, %xmm10
        xorpd   %xmm11, %xmm11
        ucomisd %xmm10, %xmm11
        jb      1f
        movapd  %xmm2, %xmm13
        movapd  %xmm2, %xmm14
1:
        movsd   %xmm13, -320+8*\k(%rbp)
        movsd   %xmm14, -256+8*\k(%rbp)
        .endm

        .macro TINYCHK off
        movsd   \off(%rbp), %xmm0
        ucomisd %xmm14, %xmm0
        jbe     1f
        ucomisd %xmm0, %xmm15
        ja      .Lzero
1:
        .endm

        .macro UFK sb, ub, fb
        movsd   \sb(%rbp), %xmm0
        movsd   \sb+8(%rbp), %xmm1
        movsd   \sb+16(%rbp), %xmm2
        movsd   \sb+24(%rbp), %xmm3
        movsd   \sb+32(%rbp), %xmm4
        movapd  %xmm1, %xmm6
        mulsd   %xmm1, %xmm6
        movapd  %xmm2, %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm6
        movapd  %xmm3, %xmm7
        mulsd   %xmm3, %xmm7
        addsd   %xmm7, %xmm6
        movsd   HALF(%rip), %xmm7
        mulsd   %xmm0, %xmm7
        mulsd   %xmm6, %xmm7
        addsd   \sb+48(%rbp), %xmm7
        movsd   %xmm0, \ub(%rbp)
        movapd  %xmm0, %xmm8
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, \ub+8(%rbp)
        movsd   %xmm8, \fb(%rbp)
        movapd  %xmm0, %xmm9
        mulsd   %xmm2, %xmm9
        movsd   %xmm9, \ub+16(%rbp)
        movapd  %xmm0, %xmm9
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, \ub+24(%rbp)
        movsd   %xmm7, \ub+32(%rbp)
        movapd  %xmm8, %xmm9
        mulsd   %xmm1, %xmm9
        addsd   %xmm4, %xmm9
        movsd   %xmm9, \fb+8(%rbp)
        movapd  %xmm8, %xmm9
        mulsd   %xmm2, %xmm9
        movsd   %xmm9, \fb+16(%rbp)
        movapd  %xmm8, %xmm9
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, \fb+24(%rbp)
        movapd  %xmm7, %xmm9
        addsd   %xmm4, %xmm9
        mulsd   %xmm1, %xmm9
        movsd   %xmm9, \fb+32(%rbp)
        .endm

        .macro CVAL off, r0, r1, r2, r3, r4
        movsd   \off(%rbx), \r0
        movsd   \off+8(%rbx), \r1
        mulsd   \r0, \r1
        movsd   \off+16(%rbx), \r2
        mulsd   \r0, \r2
        movsd   \off+24(%rbx), \r3
        mulsd   \r0, \r3
        movsd   \off+8(%rbx), %xmm11
        mulsd   %xmm11, %xmm11
        movsd   \off+16(%rbx), %xmm12
        mulsd   %xmm12, %xmm12
        addsd   %xmm12, %xmm11
        movsd   \off+24(%rbx), %xmm12
        mulsd   %xmm12, %xmm12
        addsd   %xmm12, %xmm11
        movsd   HALF(%rip), \r4
        mulsd   \r0, \r4
        mulsd   %xmm11, \r4
        addsd   \off+48(%rbx), \r4
        .endm

        .macro VOUT a, b, k
        subsd   \b, \a
        mulsd   %xmm0, \a
        addsd   -360+8*\k(%rbp), \a
        movsd   \a, 8*\k(%r15)
        .endm

        .macro STAROUT r, k
        subsd   8*\k(%rdi), \r
        mulsd   %xmm15, \r
        addsd   8*\k(%r8), \r
        movsd   \r, -360+8*\k(%rbp)
        .endm

        .macro COPYCRPR
        movupd  -320(%rbp), %xmm0
        movupd  %xmm0, -192(%rbp)
        movupd  -304(%rbp), %xmm0
        movupd  %xmm0, -176(%rbp)
        movupd  -288(%rbp), %xmm0
        movupd  %xmm0, -160(%rbp)
        movsd   -272(%rbp), %xmm0
        movsd   %xmm0, -144(%rbp)
        .endm

        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $488, %rsp

        movsd   %xmm0, -48(%rbp)
        movsd   %xmm1, -56(%rbp)
        movsd   %xmm2, -64(%rbp)
        movsd   %xmm3, -72(%rbp)
        movq    %rcx, -104(%rbp)
        movsd   K13(%rip), %xmm0
        divsd   K12(%rip), %xmm0
        movsd   %xmm0, -88(%rbp)
        movsd   K085(%rip), %xmm0
        subsd   K075(%rip), %xmm0
        movsd   %xmm0, -96(%rbp)

        leaq    1(%rdi), %r12
        movq    %rdx, %r14
        movq    %r8, %r15
        leaq    168(%rsi), %rbx          # cell -1
        call    .Lcell
        COPYCRPR
        addq    $56, %rbx                # cell 0

.Lloop:
        call    .Lcell

        movsd   -48(%rbp), %xmm15
        xorpd   %xmm14, %xmm14
        TINYCHK -192
        TINYCHK -256
        TINYCHK -160
        TINYCHK -224

        movsd   -152(%rbp), %xmm0
        mulsd   -160(%rbp), %xmm0
        divsd   -192(%rbp), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   -216(%rbp), %xmm1
        mulsd   -224(%rbp), %xmm1
        divsd   -256(%rbp), %xmm1
        sqrtsd  %xmm1, %xmm1
        movsd   -184(%rbp), %xmm2
        movsd   -248(%rbp), %xmm3
        movapd  %xmm2, %xmm4
        subsd   %xmm0, %xmm4
        movapd  %xmm3, %xmm5
        subsd   %xmm1, %xmm5
        minsd   %xmm5, %xmm4
        movapd  %xmm2, %xmm6
        addsd   %xmm0, %xmm6
        movapd  %xmm3, %xmm7
        addsd   %xmm1, %xmm7
        maxsd   %xmm7, %xmm6
        movsd   %xmm4, -112(%rbp)
        movsd   %xmm6, -120(%rbp)

        UFK     -192, -400, -480
        UFK     -256, -440, -520

        movsd   -112(%rbp), %xmm12
        movsd   -120(%rbp), %xmm13
        xorpd   %xmm14, %xmm14

        cmpq    $0, -104(%rbp)
        je      .Lhllc
        cmpq    $0, (%r14)
        jne     .Lhll
        cmpq    $0, 8(%r14)
        je      .Lhllc
.Lhll:
        ucomisd %xmm14, %xmm12
        ja      .LcopyFL
        ucomisd %xmm13, %xmm14
        ja      .LcopyFR
        movapd  %xmm13, %xmm11
        subsd   %xmm12, %xmm11
        movapd  %xmm13, %xmm10
        mulsd   %xmm12, %xmm10
        xorl    %eax, %eax
1:
        movsd   -480(%rbp,%rax), %xmm0
        mulsd   %xmm13, %xmm0
        movsd   -520(%rbp,%rax), %xmm1
        mulsd   %xmm12, %xmm1
        subsd   %xmm1, %xmm0
        movsd   -440(%rbp,%rax), %xmm2
        subsd   -400(%rbp,%rax), %xmm2
        mulsd   %xmm10, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm11, %xmm0
        movsd   %xmm0, -360(%rbp,%rax)
        addq    $8, %rax
        cmpq    $40, %rax
        jne     1b
        jmp     .Lvisc

.Lhllc:
        ucomisd %xmm14, %xmm12
        jae     .LcopyFL
        movapd  %xmm13, %xmm0
        subsd   -248(%rbp), %xmm0        # SR - uR
        movapd  %xmm12, %xmm1
        subsd   -184(%rbp), %xmm1        # SL - uL
        movsd   -256(%rbp), %xmm2
        mulsd   -248(%rbp), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   -192(%rbp), %xmm3
        mulsd   -184(%rbp), %xmm3
        mulsd   %xmm1, %xmm3
        subsd   %xmm3, %xmm2
        addsd   -160(%rbp), %xmm2
        subsd   -224(%rbp), %xmm2
        movsd   -256(%rbp), %xmm3
        mulsd   %xmm0, %xmm3
        movsd   -192(%rbp), %xmm4
        mulsd   %xmm1, %xmm4
        subsd   %xmm4, %xmm3
        divsd   %xmm3, %xmm2             # qs
        movapd  %xmm2, %xmm5
        subsd   -184(%rbp), %xmm5
        mulsd   %xmm5, %xmm4
        addsd   -160(%rbp), %xmm4        # ps
        ucomisd %xmm14, %xmm2
        jae     .LselL
        ucomisd %xmm14, %xmm13
        jae     .LselR
        jmp     .LcopyFR
.LselL:
        leaq    -192(%rbp), %rsi
        leaq    -400(%rbp), %rdi
        leaq    -480(%rbp), %r8
        movapd  %xmm12, %xmm15
        jmp     .Lstar
.LselR:
        leaq    -256(%rbp), %rsi
        leaq    -440(%rbp), %rdi
        leaq    -520(%rbp), %r8
        movapd  %xmm13, %xmm15
.Lstar:
        movapd  %xmm15, %xmm5
        subsd   8(%rsi), %xmm5           # S - uK
        movapd  %xmm15, %xmm6
        subsd   %xmm2, %xmm6             # d
        movsd   (%rsi), %xmm7
        mulsd   %xmm5, %xmm7
        divsd   %xmm6, %xmm7             # Us0
        movapd  %xmm7, %xmm8
        mulsd   %xmm2, %xmm8             # Us1
        movsd   (%rsi), %xmm9
        mulsd   16(%rsi), %xmm9
        mulsd   %xmm5, %xmm9
        divsd   %xmm6, %xmm9             # Us2
        movsd   (%rsi), %xmm10
        mulsd   24(%rsi), %xmm10
        mulsd   %xmm5, %xmm10
        divsd   %xmm6, %xmm10            # Us3
        movsd   32(%rdi), %xmm11
        mulsd   %xmm5, %xmm11
        divsd   %xmm6, %xmm11
        movapd  %xmm4, %xmm0
        mulsd   %xmm2, %xmm0
        movsd   32(%rsi), %xmm1
        mulsd   8(%rsi), %xmm1
        subsd   %xmm1, %xmm0
        divsd   %xmm6, %xmm0
        addsd   %xmm0, %xmm11            # Us4
        STAROUT %xmm7, 0
        STAROUT %xmm8, 1
        STAROUT %xmm9, 2
        STAROUT %xmm10, 3
        STAROUT %xmm11, 4
        jmp     .Lvisc

.LcopyFL:
        xorl    %eax, %eax
1:
        movsd   -480(%rbp,%rax), %xmm0
        movsd   %xmm0, -360(%rbp,%rax)
        addq    $8, %rax
        cmpq    $40, %rax
        jne     1b
        jmp     .Lvisc

.LcopyFR:
        xorl    %eax, %eax
1:
        movsd   -520(%rbp,%rax), %xmm0
        movsd   %xmm0, -360(%rbp,%rax)
        addq    $8, %rax
        cmpq    $40, %rax
        jne     1b
        jmp     .Lvisc

.Lzero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, -360(%rbp)
        movsd   %xmm0, -352(%rbp)
        movsd   %xmm0, -344(%rbp)
        movsd   %xmm0, -336(%rbp)
        movsd   %xmm0, -328(%rbp)

.Lvisc:
        movsd   -48(%rbx), %xmm0         # uA
        subsd   8(%rbx), %xmm0           # uA - uB
        maxsd   ZERO(%rip), %xmm0
        mulsd   -72(%rbp), %xmm0         # nu
        CVAL    -56, %xmm1, %xmm2, %xmm3, %xmm4, %xmm5
        CVAL    0, %xmm6, %xmm7, %xmm8, %xmm9, %xmm10
        VOUT    %xmm1, %xmm6, 0
        VOUT    %xmm2, %xmm7, 1
        VOUT    %xmm3, %xmm8, 2
        VOUT    %xmm4, %xmm9, 3
        VOUT    %xmm5, %xmm10, 4

        COPYCRPR
        addq    $56, %rbx
        addq    $8, %r14
        addq    $40, %r15
        decq    %r12
        jnz     .Lloop

        addq    $488, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

# local helper: rbx -> cell c; computes flat[c], left (CL) and right (CR) states
.Lcell:
        movsd   ONE(%rip), %xmm14
        FLATJ   -56
        FLATJ   0
        FLATJ   56
        movsd   %xmm14, -80(%rbp)
        WENOK   0
        WENOK   1
        WENOK   2
        WENOK   3
        WENOK   4
        WENOK   5
        WENOK   6
        movsd   -256(%rbp), %xmm0
        maxsd   -56(%rbp), %xmm0
        movsd   %xmm0, -256(%rbp)
        movsd   -320(%rbp), %xmm0
        maxsd   -56(%rbp), %xmm0
        movsd   %xmm0, -320(%rbp)
        movsd   -224(%rbp), %xmm0
        maxsd   -64(%rbp), %xmm0
        movsd   %xmm0, -224(%rbp)
        movsd   -288(%rbp), %xmm0
        maxsd   -64(%rbp), %xmm0
        movsd   %xmm0, -288(%rbp)
        ret

        .size   spark_faceflux, .-spark_faceflux
        .section .note.GNU-stack,"",@progbits
