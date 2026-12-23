        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function

# stack layout (offsets from %rsp)
#   0 tiny, 8 smalldens, 16 smallpres, 24 cvisc
#  32 coef, 40 1-coef, 48 (0.85-0.75), 56 13/12
#  64 prevR[7], 128 curL[7], 192 curR[7]
# 256 UL[5], 296 FL[5], 336 UR[5], 376 FR[5], 416 cL, 424 cR

.macro FLAT off
        movsd   \off+56+32(%r13), %xmm0
        subsd   \off-56+32(%r13), %xmm0
        andpd   ABSMASK(%rip), %xmm0
        movsd   \off+112+32(%r13), %xmm1
        subsd   \off-112+32(%r13), %xmm1
        andpd   ABSMASK(%rip), %xmm1
        maxsd   C1E99(%rip), %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2
        movsd   \off+40(%r13), %xmm1
        mulsd   \off+32(%r13), %xmm1
        movapd  %xmm0, %xmm3
        divsd   %xmm1, %xmm3
        movsd   C085(%rip), %xmm4
        subsd   %xmm2, %xmm4
        divsd   48(%rsp), %xmm4
        minsd   ONE(%rip), %xmm4
        maxsd   ZERO(%rip), %xmm4
        movsd   C075(%rip), %xmm5
        subsd   %xmm3, %xmm5
        divsd   HALF2(%rip), %xmm5
        minsd   ONE(%rip), %xmm5
        maxsd   %xmm5, %xmm4
        movsd   ONE(%rip), %xmm7
        movsd   \off+56+8(%r13), %xmm6
        ucomisd \off-56+8(%r13), %xmm6
        jae     1f
        movapd  %xmm4, %xmm7
1:
        minsd   %xmm7, %xmm8
.endm

.macro TINYCHK off
        movsd   \off(%rsp), %xmm0
        ucomisd ZERO(%rip), %xmm0
        jbe     3f
        ucomisd 0(%rsp), %xmm0
        jb      .Lzeroflux
3:
.endm

.macro SIDE st, U, F, cs
        movsd   \st(%rsp), %xmm0
        movsd   \st+8(%rsp), %xmm1
        movsd   \st+16(%rsp), %xmm2
        movsd   \st+24(%rsp), %xmm3
        movsd   \st+32(%rsp), %xmm4
        movsd   \st+40(%rsp), %xmm5
        mulsd   %xmm4, %xmm5
        divsd   %xmm0, %xmm5
        sqrtsd  %xmm5, %xmm5
        movsd   %xmm5, \cs(%rsp)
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
        addsd   \st+48(%rsp), %xmm7
        movsd   %xmm0, \U(%rsp)
        movapd  %xmm0, %xmm8
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, \U+8(%rsp)
        movsd   %xmm8, \F(%rsp)
        movapd  %xmm0, %xmm9
        mulsd   %xmm2, %xmm9
        movsd   %xmm9, \U+16(%rsp)
        movapd  %xmm0, %xmm10
        mulsd   %xmm3, %xmm10
        movsd   %xmm10, \U+24(%rsp)
        movsd   %xmm7, \U+32(%rsp)
        movapd  %xmm8, %xmm11
        mulsd   %xmm1, %xmm11
        addsd   %xmm4, %xmm11
        movsd   %xmm11, \F+8(%rsp)
        movapd  %xmm8, %xmm11
        mulsd   %xmm2, %xmm11
        movsd   %xmm11, \F+16(%rsp)
        movapd  %xmm8, %xmm11
        mulsd   %xmm3, %xmm11
        movsd   %xmm11, \F+24(%rsp)
        movapd  %xmm7, %xmm11
        addsd   %xmm4, %xmm11
        mulsd   %xmm1, %xmm11
        movsd   %xmm11, \F+32(%rsp)
.endm

.macro CONS b, r0, r1, r2, r3, r4
        movsd   \b(%r13), \r0
        movsd   \b+8(%r13), %xmm11
        movapd  \r0, \r1
        mulsd   %xmm11, \r1
        movsd   \b+16(%r13), %xmm12
        movapd  \r0, \r2
        mulsd   %xmm12, \r2
        movsd   \b+24(%r13), %xmm13
        movapd  \r0, \r3
        mulsd   %xmm13, \r3
        mulsd   %xmm11, %xmm11
        mulsd   %xmm12, %xmm12
        addsd   %xmm12, %xmm11
        mulsd   %xmm13, %xmm13
        addsd   %xmm13, %xmm11
        movsd   HALF(%rip), \r4
        mulsd   \r0, \r4
        mulsd   %xmm11, \r4
        addsd   \b+48(%r13), \r4
.endm

spark_faceflux:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $512, %rsp

        movsd   %xmm0, 0(%rsp)
        movsd   %xmm1, 8(%rsp)
        movsd   %xmm2, 16(%rsp)
        movsd   %xmm3, 24(%rsp)
        movsd   C085(%rip), %xmm0
        subsd   C075(%rip), %xmm0
        movsd   %xmm0, 48(%rsp)
        movsd   C13(%rip), %xmm0
        divsd   C12(%rip), %xmm0
        movsd   %xmm0, 56(%rsp)

        movq    %rdi, %r12
        leaq    168(%rsi), %r13          # cell -1
        movq    $-1, %r14
        movq    %r8, %r15
        movq    %rdx, %rbx
        movq    %rcx, %rbp

.Lcell:
        # ---- flattening ----
        movsd   ONE(%rip), %xmm8
        FLAT    -56
        FLAT    0
        FLAT    56
        movsd   %xmm8, 32(%rsp)
        movsd   ONE(%rip), %xmm0
        subsd   %xmm8, %xmm0
        movsd   %xmm0, 40(%rsp)

        # ---- reconstruction ----
        xorl    %r11d, %r11d
        movq    %r13, %r10
.Lrecon:
        movsd   -112(%r10), %xmm0
        movsd   -56(%r10), %xmm1
        movsd   (%r10), %xmm2
        movsd   56(%r10), %xmm3
        movsd   112(%r10), %xmm4
        # b1
        movapd  %xmm1, %xmm8
        addsd   %xmm1, %xmm8
        movapd  %xmm0, %xmm5
        subsd   %xmm8, %xmm5
        addsd   %xmm2, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   56(%rsp), %xmm5
        movsd   C4(%rip), %xmm8
        mulsd   %xmm1, %xmm8
        movapd  %xmm0, %xmm9
        subsd   %xmm8, %xmm9
        movsd   C3(%rip), %xmm8
        mulsd   %xmm2, %xmm8
        addsd   %xmm8, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   C025(%rip), %xmm9
        addsd   %xmm9, %xmm5
        # b2
        movapd  %xmm2, %xmm8
        addsd   %xmm2, %xmm8
        movapd  %xmm1, %xmm6
        subsd   %xmm8, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   56(%rsp), %xmm6
        movapd  %xmm1, %xmm9
        subsd   %xmm3, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   C025(%rip), %xmm9
        addsd   %xmm9, %xmm6
        # b3
        movapd  %xmm3, %xmm8
        addsd   %xmm3, %xmm8
        movapd  %xmm2, %xmm7
        subsd   %xmm8, %xmm7
        addsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   56(%rsp), %xmm7
        movsd   C3(%rip), %xmm9
        mulsd   %xmm2, %xmm9
        movsd   C4(%rip), %xmm8
        mulsd   %xmm3, %xmm8
        subsd   %xmm8, %xmm9
        addsd   %xmm4, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   C025(%rip), %xmm9
        addsd   %xmm9, %xmm7
        # tau
        movapd  %xmm5, %xmm8
        subsd   %xmm7, %xmm8
        andpd   ABSMASK(%rip), %xmm8
        # c1, c2, c3
        addsd   C1E36(%rip), %xmm5
        movapd  %xmm8, %xmm9
        divsd   %xmm5, %xmm9
        addsd   ONE(%rip), %xmm9
        movapd  %xmm9, %xmm5
        addsd   C1E36(%rip), %xmm6
        movapd  %xmm8, %xmm9
        divsd   %xmm6, %xmm9
        addsd   ONE(%rip), %xmm9
        movapd  %xmm9, %xmm6
        addsd   C1E36(%rip), %xmm7
        movapd  %xmm8, %xmm9
        divsd   %xmm7, %xmm9
        addsd   ONE(%rip), %xmm9
        movapd  %xmm9, %xmm7

        # right-face value
        movsd   C01(%rip), %xmm8
        mulsd   %xmm5, %xmm8
        movsd   C06(%rip), %xmm9
        mulsd   %xmm6, %xmm9
        movsd   C03(%rip), %xmm10
        mulsd   %xmm7, %xmm10
        movapd  %xmm8, %xmm11
        addsd   %xmm9, %xmm11
        addsd   %xmm10, %xmm11
        divsd   %xmm11, %xmm8
        divsd   %xmm11, %xmm9
        divsd   %xmm11, %xmm10
        movsd   C2(%rip), %xmm12
        mulsd   %xmm0, %xmm12
        movsd   C7(%rip), %xmm13
        mulsd   %xmm1, %xmm13
        subsd   %xmm13, %xmm12
        movsd   C11(%rip), %xmm13
        mulsd   %xmm2, %xmm13
        addsd   %xmm13, %xmm12
        divsd   C6(%rip), %xmm12
        mulsd   %xmm12, %xmm8
        movsd   C5(%rip), %xmm12
        mulsd   %xmm2, %xmm12
        subsd   %xmm1, %xmm12
        movsd   C2(%rip), %xmm13
        mulsd   %xmm3, %xmm13
        addsd   %xmm13, %xmm12
        divsd   C6(%rip), %xmm12
        mulsd   %xmm12, %xmm9
        addsd   %xmm9, %xmm8
        movsd   C2(%rip), %xmm12
        mulsd   %xmm2, %xmm12
        movsd   C5(%rip), %xmm13
        mulsd   %xmm3, %xmm13
        addsd   %xmm13, %xmm12
        subsd   %xmm4, %xmm12
        divsd   C6(%rip), %xmm12
        mulsd   %xmm12, %xmm10
        addsd   %xmm10, %xmm8
        movapd  %xmm8, %xmm14

        # left-face value
        movsd   C03(%rip), %xmm8
        mulsd   %xmm5, %xmm8
        movsd   C06(%rip), %xmm9
        mulsd   %xmm6, %xmm9
        movsd   C01(%rip), %xmm10
        mulsd   %xmm7, %xmm10
        movapd  %xmm8, %xmm11
        addsd   %xmm9, %xmm11
        addsd   %xmm10, %xmm11
        divsd   %xmm11, %xmm8
        divsd   %xmm11, %xmm9
        divsd   %xmm11, %xmm10
        movsd   C5(%rip), %xmm12
        mulsd   %xmm1, %xmm12
        subsd   %xmm0, %xmm12
        movsd   C2(%rip), %xmm13
        mulsd   %xmm2, %xmm13
        addsd   %xmm13, %xmm12
        divsd   C6(%rip), %xmm12
        mulsd   %xmm12, %xmm8
        movsd   C2(%rip), %xmm12
        mulsd   %xmm1, %xmm12
        movsd   C5(%rip), %xmm13
        mulsd   %xmm2, %xmm13
        addsd   %xmm13, %xmm12
        subsd   %xmm3, %xmm12
        divsd   C6(%rip), %xmm12
        mulsd   %xmm12, %xmm9
        addsd   %xmm9, %xmm8
        movsd   C11(%rip), %xmm12
        mulsd   %xmm2, %xmm12
        movsd   C7(%rip), %xmm13
        mulsd   %xmm3, %xmm13
        subsd   %xmm13, %xmm12
        movsd   C2(%rip), %xmm13
        mulsd   %xmm4, %xmm13
        addsd   %xmm13, %xmm12
        divsd   C6(%rip), %xmm12
        mulsd   %xmm12, %xmm10
        addsd   %xmm10, %xmm8
        movapd  %xmm8, %xmm15

        # mixing with cell value
        movsd   32(%rsp), %xmm8
        movsd   40(%rsp), %xmm9
        mulsd   %xmm2, %xmm9
        mulsd   %xmm8, %xmm14
        addsd   %xmm9, %xmm14
        mulsd   %xmm8, %xmm15
        addsd   %xmm9, %xmm15
        movapd  %xmm14, %xmm10
        subsd   %xmm2, %xmm10
        movapd  %xmm2, %xmm11
        subsd   %xmm15, %xmm11
        mulsd   %xmm11, %xmm10
        ucomisd ZERO(%rip), %xmm10
        ja      2f
        movapd  %xmm2, %xmm14
        movapd  %xmm2, %xmm15
2:
        movsd   %xmm14, 192(%rsp,%r11,8)
        movsd   %xmm15, 128(%rsp,%r11,8)
        addq    $8, %r10
        incq    %r11
        cmpq    $7, %r11
        jb      .Lrecon

        # floors
        movsd   128(%rsp), %xmm0
        maxsd   8(%rsp), %xmm0
        movsd   %xmm0, 128(%rsp)
        movsd   192(%rsp), %xmm0
        maxsd   8(%rsp), %xmm0
        movsd   %xmm0, 192(%rsp)
        movsd   160(%rsp), %xmm0
        maxsd   16(%rsp), %xmm0
        movsd   %xmm0, 160(%rsp)
        movsd   224(%rsp), %xmm0
        maxsd   16(%rsp), %xmm0
        movsd   %xmm0, 224(%rsp)

        testq   %r14, %r14
        jl      .Lnoface

        # ---- Riemann solver at face c ----
        TINYCHK 64
        TINYCHK 96
        TINYCHK 128
        TINYCHK 160

        SIDE    64, 256, 296, 416
        SIDE    128, 336, 376, 424

        movsd   72(%rsp), %xmm12
        subsd   416(%rsp), %xmm12
        movsd   136(%rsp), %xmm0
        subsd   424(%rsp), %xmm0
        minsd   %xmm0, %xmm12            # SL
        movsd   72(%rsp), %xmm13
        addsd   416(%rsp), %xmm13
        movsd   136(%rsp), %xmm0
        addsd   424(%rsp), %xmm0
        maxsd   %xmm0, %xmm13            # SR

        testq   %rbp, %rbp
        jz      .Lhllc
        cmpq    $0, (%rbx,%r14,8)
        jne     .Lhll
        cmpq    $0, 8(%rbx,%r14,8)
        jne     .Lhll
        jmp     .Lhllc

.Lhll:
        ucomisd ZERO(%rip), %xmm12
        ja      .LcopyFL
        ucomisd ZERO(%rip), %xmm13
        jb      .LcopyFR
        movapd  %xmm13, %xmm14
        subsd   %xmm12, %xmm14
        movapd  %xmm13, %xmm15
        mulsd   %xmm12, %xmm15
        .irp k, 0, 8, 16, 24, 32
        movsd   296+\k(%rsp), %xmm0
        mulsd   %xmm13, %xmm0
        movsd   376+\k(%rsp), %xmm1
        mulsd   %xmm12, %xmm1
        subsd   %xmm1, %xmm0
        movsd   336+\k(%rsp), %xmm1
        subsd   256+\k(%rsp), %xmm1
        mulsd   %xmm15, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm14, %xmm0
        movsd   %xmm0, \k(%r15)
        .endr
        jmp     .Lvisc

.LcopyFL:
        .irp k, 0, 8, 16, 24, 32
        movsd   296+\k(%rsp), %xmm0
        movsd   %xmm0, \k(%r15)
        .endr
        jmp     .Lvisc

.LcopyFR:
        .irp k, 0, 8, 16, 24, 32
        movsd   376+\k(%rsp), %xmm0
        movsd   %xmm0, \k(%r15)
        .endr
        jmp     .Lvisc

.Lhllc:
        ucomisd ZERO(%rip), %xmm12
        jae     .LcopyFL
        movsd   128(%rsp), %xmm0         # rhoR
        movsd   136(%rsp), %xmm1         # uR
        movsd   64(%rsp), %xmm2          # rhoL
        movsd   72(%rsp), %xmm3          # uL
        movapd  %xmm13, %xmm4
        subsd   %xmm1, %xmm4             # SR-uR
        movapd  %xmm12, %xmm5
        subsd   %xmm3, %xmm5             # SL-uL
        movapd  %xmm0, %xmm6
        mulsd   %xmm1, %xmm6
        mulsd   %xmm4, %xmm6
        movapd  %xmm2, %xmm7
        mulsd   %xmm3, %xmm7
        mulsd   %xmm5, %xmm7
        subsd   %xmm7, %xmm6
        addsd   96(%rsp), %xmm6
        subsd   160(%rsp), %xmm6
        movapd  %xmm0, %xmm7
        mulsd   %xmm4, %xmm7
        movapd  %xmm2, %xmm8
        mulsd   %xmm5, %xmm8
        subsd   %xmm8, %xmm7
        divsd   %xmm7, %xmm6             # qs
        movapd  %xmm2, %xmm7
        mulsd   %xmm5, %xmm7
        movapd  %xmm6, %xmm8
        subsd   %xmm3, %xmm8
        mulsd   %xmm8, %xmm7
        addsd   96(%rsp), %xmm7          # ps
        ucomisd ZERO(%rip), %xmm6
        jae     .LstarL
        ucomisd ZERO(%rip), %xmm13
        jb      .LcopyFR
        leaq    128(%rsp), %rax
        leaq    336(%rsp), %rcx
        leaq    376(%rsp), %rdx
        movapd  %xmm13, %xmm9
        jmp     .Lstar
.LstarL:
        leaq    64(%rsp), %rax
        leaq    256(%rsp), %rcx
        leaq    296(%rsp), %rdx
        movapd  %xmm12, %xmm9
.Lstar:
        movapd  %xmm9, %xmm10
        subsd   %xmm6, %xmm10            # S-qs
        movapd  %xmm9, %xmm11
        subsd   8(%rax), %xmm11
        divsd   %xmm10, %xmm11           # r
        movsd   (%rax), %xmm0            # rho
        # mass
        movapd  %xmm0, %xmm1
        mulsd   %xmm11, %xmm1
        subsd   (%rcx), %xmm1
        mulsd   %xmm9, %xmm1
        addsd   (%rdx), %xmm1
        movsd   %xmm1, (%r15)
        # x-momentum
        movapd  %xmm0, %xmm1
        mulsd   %xmm11, %xmm1
        mulsd   %xmm6, %xmm1
        subsd   8(%rcx), %xmm1
        mulsd   %xmm9, %xmm1
        addsd   8(%rdx), %xmm1
        movsd   %xmm1, 8(%r15)
        # y-momentum
        movapd  %xmm0, %xmm1
        mulsd   16(%rax), %xmm1
        mulsd   %xmm11, %xmm1
        subsd   16(%rcx), %xmm1
        mulsd   %xmm9, %xmm1
        addsd   16(%rdx), %xmm1
        movsd   %xmm1, 16(%r15)
        # z-momentum
        movapd  %xmm0, %xmm1
        mulsd   24(%rax), %xmm1
        mulsd   %xmm11, %xmm1
        subsd   24(%rcx), %xmm1
        mulsd   %xmm9, %xmm1
        addsd   24(%rdx), %xmm1
        movsd   %xmm1, 24(%r15)
        # energy
        movsd   32(%rcx), %xmm1
        mulsd   %xmm11, %xmm1
        movapd  %xmm7, %xmm2
        mulsd   %xmm6, %xmm2
        movsd   32(%rax), %xmm3
        mulsd   8(%rax), %xmm3
        subsd   %xmm3, %xmm2
        divsd   %xmm10, %xmm2
        addsd   %xmm2, %xmm1
        subsd   32(%rcx), %xmm1
        mulsd   %xmm9, %xmm1
        addsd   32(%rdx), %xmm1
        movsd   %xmm1, 32(%r15)
        jmp     .Lvisc

.Lzeroflux:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, (%r15)
        movsd   %xmm0, 8(%r15)
        movsd   %xmm0, 16(%r15)
        movsd   %xmm0, 24(%r15)
        movsd   %xmm0, 32(%r15)

.Lvisc:
        movsd   -48(%r13), %xmm0
        subsd   8(%r13), %xmm0
        maxsd   ZERO(%rip), %xmm0
        mulsd   24(%rsp), %xmm0          # nu
        CONS    -56, %xmm1, %xmm2, %xmm3, %xmm4, %xmm5
        CONS    0, %xmm6, %xmm7, %xmm8, %xmm9, %xmm10
        subsd   %xmm6, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   (%r15), %xmm1
        movsd   %xmm1, (%r15)
        subsd   %xmm7, %xmm2
        mulsd   %xmm0, %xmm2
        addsd   8(%r15), %xmm2
        movsd   %xmm2, 8(%r15)
        subsd   %xmm8, %xmm3
        mulsd   %xmm0, %xmm3
        addsd   16(%r15), %xmm3
        movsd   %xmm3, 16(%r15)
        subsd   %xmm9, %xmm4
        mulsd   %xmm0, %xmm4
        addsd   24(%r15), %xmm4
        movsd   %xmm4, 24(%r15)
        subsd   %xmm10, %xmm5
        mulsd   %xmm0, %xmm5
        addsd   32(%r15), %xmm5
        movsd   %xmm5, 32(%r15)
        addq    $40, %r15

.Lnoface:
        .irp k, 0, 8, 16, 24, 32, 40, 48
        movsd   192+\k(%rsp), %xmm0
        movsd   %xmm0, 64+\k(%rsp)
        .endr
        addq    $56, %r13
        incq    %r14
        cmpq    %r12, %r14
        jle     .Lcell

        addq    $512, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   spark_faceflux, .-spark_faceflux

        .section .rodata
        .align  16
ABSMASK: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
ONE:    .double 1.0
ZERO:   .double 0.0
HALF:   .double 0.5
HALF2:  .double 0.5
C085:   .double 0.85
C075:   .double 0.75
C025:   .double 0.25
C1E99:  .double 1e-99
C1E36:  .double 1e-36
C13:    .double 13.0
C12:    .double 12.0
C2:     .double 2.0
C3:     .double 3.0
C4:     .double 4.0
C5:     .double 5.0
C6:     .double 6.0
C7:     .double 7.0
C11:    .double 11.0
C01:    .double 0.1
C06:    .double 0.6
C03:    .double 0.3

        .section .note.GNU-stack,"",@progbits
