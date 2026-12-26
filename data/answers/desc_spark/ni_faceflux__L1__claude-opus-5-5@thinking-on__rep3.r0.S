        .equ TINY,   0
        .equ SMALLD, 8
        .equ SMALLP, 16
        .equ CVISC,  24
        .equ HYB,    32
        .equ FLAT,   40
        .equ PREVR,  64
        .equ CURL,   128
        .equ CURR,   192
        .equ UL,     256
        .equ UR,     304
        .equ FL,     352
        .equ FR,     400
        .equ FBUF,   448
        .equ CA,     496
        .equ CB,     544
        .equ SLV,    592
        .equ SRV,    600
        .equ FRAME,  648

        .macro UCALC so, sr, uo
        vmovsd  \so(\sr), %xmm0
        vmovsd  \so+8(\sr), %xmm1
        vmovsd  \so+16(\sr), %xmm2
        vmovsd  \so+24(\sr), %xmm3
        vmovsd  %xmm0, \uo(%rsp)
        vmulsd  %xmm1, %xmm0, %xmm4
        vmovsd  %xmm4, \uo+8(%rsp)
        vmulsd  %xmm2, %xmm0, %xmm4
        vmovsd  %xmm4, \uo+16(%rsp)
        vmulsd  %xmm3, %xmm0, %xmm4
        vmovsd  %xmm4, \uo+24(%rsp)
        vmulsd  %xmm1, %xmm1, %xmm4
        vmulsd  %xmm2, %xmm2, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmulsd  %xmm3, %xmm3, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmulsd  HALF(%rip), %xmm0, %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  \so+48(\sr), %xmm5, %xmm5
        vmovsd  %xmm5, \uo+32(%rsp)
        .endm

        .macro FCALC so, uo, fo
        vmovsd  \so+8(%rsp), %xmm1
        vmovsd  \so+32(%rsp), %xmm2
        vmulsd  \uo(%rsp), %xmm1, %xmm0
        vmovsd  %xmm0, \fo(%rsp)
        vmulsd  \uo+8(%rsp), %xmm1, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, \fo+8(%rsp)
        vmulsd  \uo+16(%rsp), %xmm1, %xmm0
        vmovsd  %xmm0, \fo+16(%rsp)
        vmulsd  \uo+24(%rsp), %xmm1, %xmm0
        vmovsd  %xmm0, \fo+24(%rsp)
        vmovsd  \uo+32(%rsp), %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vmulsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, \fo+32(%rsp)
        .endm

        .macro COPY5 src
        vmovups \src(%rsp), %ymm0
        vmovups %ymm0, FBUF(%rsp)
        vmovsd  \src+32(%rsp), %xmm0
        vmovsd  %xmm0, FBUF+32(%rsp)
        .endm

        .text
        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $FRAME, %rsp

        vmovsd  %xmm0, TINY(%rsp)
        vmovsd  %xmm1, SMALLD(%rsp)
        vmovsd  %xmm2, SMALLP(%rsp)
        vmovsd  %xmm3, CVISC(%rsp)
        movq    %rcx, HYB(%rsp)
        movq    %rdi, %rbp
        movq    %rdx, %rbx
        leaq    112(%rsi), %r12          # cell -1
        movq    %r8, %r14
        movq    $-1, %r15

.Lcell:
        # ---------- flattening ----------
        vmovsd  32+56(%r12), %xmm0
        vsubsd  32-56(%r12), %xmm0, %xmm0
        vandpd  ABSM(%rip), %xmm0, %xmm0         # d1
        vmovsd  32+112(%r12), %xmm1
        vsubsd  32-112(%r12), %xmm1, %xmm1
        vandpd  ABSM(%rip), %xmm1, %xmm1         # d2
        vmaxsd  TINY99(%rip), %xmm1, %xmm1
        vdivsd  %xmm1, %xmm0, %xmm2              # b
        vmovsd  40(%r12), %xmm3
        vmulsd  32(%r12), %xmm3, %xmm3
        vdivsd  %xmm3, %xmm0, %xmm3              # z
        vmovsd  C085(%rip), %xmm4
        vsubsd  %xmm2, %xmm4, %xmm4
        vdivsd  C010(%rip), %xmm4, %xmm4
        vminsd  ONE(%rip), %xmm4, %xmm4
        vxorpd  %xmm5, %xmm5, %xmm5
        vmaxsd  %xmm5, %xmm4, %xmm4              # a
        vmovsd  ONE(%rip), %xmm6                 # g
        vmovsd  8(%r12), %xmm7
        vucomisd 8+56(%r12), %xmm7               # u[c] vs u[c+1]
        jbe     .Lnog
        vmovsd  C075(%rip), %xmm6
        vsubsd  %xmm3, %xmm6, %xmm6
        vdivsd  C050(%rip), %xmm6, %xmm6
        vminsd  ONE(%rip), %xmm6, %xmm6
        vmaxsd  %xmm4, %xmm6, %xmm6
.Lnog:
        vminsd  ONE(%rip), %xmm6, %xmm6
        vmovsd  %xmm6, FLAT(%rsp)

        # ---------- reconstruction ----------
        xorl    %r13d, %r13d
.Lk:
        leaq    (%r12,%r13), %rax
        vmovsd  -112(%rax), %xmm0
        vmovsd  -56(%rax), %xmm1
        vmovsd  (%rax), %xmm2
        vmovsd  56(%rax), %xmm3
        vmovsd  112(%rax), %xmm4
        # R1
        vmulsd  C2(%rip), %xmm0, %xmm14
        vmulsd  C7(%rip), %xmm1, %xmm15
        vsubsd  %xmm15, %xmm14, %xmm14
        vmulsd  C11(%rip), %xmm2, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vdivsd  C6(%rip), %xmm14, %xmm5
        # R2
        vmulsd  C5(%rip), %xmm2, %xmm14
        vsubsd  %xmm1, %xmm14, %xmm14
        vmulsd  C2(%rip), %xmm3, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vdivsd  C6(%rip), %xmm14, %xmm6
        # R3
        vmulsd  C2(%rip), %xmm2, %xmm14
        vmulsd  C5(%rip), %xmm3, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vsubsd  %xmm4, %xmm14, %xmm14
        vdivsd  C6(%rip), %xmm14, %xmm7
        # L1
        vmulsd  C5(%rip), %xmm1, %xmm14
        vsubsd  %xmm0, %xmm14, %xmm14
        vmulsd  C2(%rip), %xmm2, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vdivsd  C6(%rip), %xmm14, %xmm8
        # L2
        vmulsd  C2(%rip), %xmm1, %xmm14
        vmulsd  C5(%rip), %xmm2, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vsubsd  %xmm3, %xmm14, %xmm14
        vdivsd  C6(%rip), %xmm14, %xmm9
        # L3
        vmulsd  C11(%rip), %xmm2, %xmm14
        vmulsd  C7(%rip), %xmm3, %xmm15
        vsubsd  %xmm15, %xmm14, %xmm14
        vmulsd  C2(%rip), %xmm4, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vdivsd  C6(%rip), %xmm14, %xmm10
        # b1
        vmulsd  C2(%rip), %xmm1, %xmm14
        vsubsd  %xmm14, %xmm0, %xmm14
        vaddsd  %xmm2, %xmm14, %xmm14
        vmulsd  %xmm14, %xmm14, %xmm14
        vmulsd  C1312(%rip), %xmm14, %xmm11
        vmulsd  C4(%rip), %xmm1, %xmm15
        vsubsd  %xmm15, %xmm0, %xmm15
        vmulsd  C3(%rip), %xmm2, %xmm14
        vaddsd  %xmm14, %xmm15, %xmm15
        vmulsd  %xmm15, %xmm15, %xmm15
        vmulsd  C025(%rip), %xmm15, %xmm15
        vaddsd  %xmm15, %xmm11, %xmm11
        # b2
        vmulsd  C2(%rip), %xmm2, %xmm14
        vsubsd  %xmm14, %xmm1, %xmm14
        vaddsd  %xmm3, %xmm14, %xmm14
        vmulsd  %xmm14, %xmm14, %xmm14
        vmulsd  C1312(%rip), %xmm14, %xmm12
        vsubsd  %xmm3, %xmm1, %xmm15
        vmulsd  %xmm15, %xmm15, %xmm15
        vmulsd  C025(%rip), %xmm15, %xmm15
        vaddsd  %xmm15, %xmm12, %xmm12
        # b3
        vmulsd  C2(%rip), %xmm3, %xmm14
        vsubsd  %xmm14, %xmm2, %xmm14
        vaddsd  %xmm4, %xmm14, %xmm14
        vmulsd  %xmm14, %xmm14, %xmm14
        vmulsd  C1312(%rip), %xmm14, %xmm13
        vmulsd  C3(%rip), %xmm2, %xmm15
        vmulsd  C4(%rip), %xmm3, %xmm14
        vsubsd  %xmm14, %xmm15, %xmm15
        vaddsd  %xmm4, %xmm15, %xmm15
        vmulsd  %xmm15, %xmm15, %xmm15
        vmulsd  C025(%rip), %xmm15, %xmm15
        vaddsd  %xmm15, %xmm13, %xmm13
        # tau, ck
        vsubsd  %xmm13, %xmm11, %xmm0
        vandpd  ABSM(%rip), %xmm0, %xmm0
        vmovsd  ONE(%rip), %xmm15
        vaddsd  EPS36(%rip), %xmm11, %xmm11
        vdivsd  %xmm11, %xmm0, %xmm11
        vaddsd  %xmm15, %xmm11, %xmm11
        vaddsd  EPS36(%rip), %xmm12, %xmm12
        vdivsd  %xmm12, %xmm0, %xmm12
        vaddsd  %xmm15, %xmm12, %xmm12
        vaddsd  EPS36(%rip), %xmm13, %xmm13
        vdivsd  %xmm13, %xmm0, %xmm13
        vaddsd  %xmm15, %xmm13, %xmm13
        # right
        vmulsd  C01(%rip), %xmm11, %xmm1
        vmulsd  C06(%rip), %xmm12, %xmm3
        vmulsd  C03(%rip), %xmm13, %xmm4
        vaddsd  %xmm3, %xmm1, %xmm14
        vaddsd  %xmm4, %xmm14, %xmm14
        vdivsd  %xmm14, %xmm1, %xmm1
        vdivsd  %xmm14, %xmm3, %xmm3
        vdivsd  %xmm14, %xmm4, %xmm4
        vmulsd  %xmm5, %xmm1, %xmm5
        vmulsd  %xmm6, %xmm3, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm7, %xmm4, %xmm7
        vaddsd  %xmm7, %xmm5, %xmm5
        # left
        vmulsd  C03(%rip), %xmm11, %xmm1
        vmulsd  C06(%rip), %xmm12, %xmm3
        vmulsd  C01(%rip), %xmm13, %xmm4
        vaddsd  %xmm3, %xmm1, %xmm14
        vaddsd  %xmm4, %xmm14, %xmm14
        vdivsd  %xmm14, %xmm1, %xmm1
        vdivsd  %xmm14, %xmm3, %xmm3
        vdivsd  %xmm14, %xmm4, %xmm4
        vmulsd  %xmm8, %xmm1, %xmm8
        vmulsd  %xmm9, %xmm3, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8
        vmulsd  %xmm10, %xmm4, %xmm10
        vaddsd  %xmm10, %xmm8, %xmm8
        # flatten
        vmovsd  FLAT(%rsp), %xmm0
        vsubsd  %xmm0, %xmm15, %xmm1
        vmulsd  %xmm0, %xmm8, %xmm8
        vmulsd  %xmm1, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm8, %xmm8
        vmulsd  %xmm0, %xmm5, %xmm5
        vaddsd  %xmm3, %xmm5, %xmm5
        vsubsd  %xmm2, %xmm5, %xmm6
        vsubsd  %xmm8, %xmm2, %xmm7
        vmulsd  %xmm7, %xmm6, %xmm6
        vxorpd  %xmm7, %xmm7, %xmm7
        vucomisd %xmm6, %xmm7
        jb      .Lkeep
        vmovapd %xmm2, %xmm8
        vmovapd %xmm2, %xmm5
.Lkeep:
        vmovsd  %xmm8, CURL(%rsp,%r13)
        vmovsd  %xmm5, CURR(%rsp,%r13)
        addq    $8, %r13
        cmpq    $56, %r13
        jne     .Lk

        # floors
        vmovsd  SMALLD(%rsp), %xmm0
        vmovsd  SMALLP(%rsp), %xmm1
        vmovsd  CURL(%rsp), %xmm2
        vmaxsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, CURL(%rsp)
        vmovsd  CURR(%rsp), %xmm2
        vmaxsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, CURR(%rsp)
        vmovsd  CURL+32(%rsp), %xmm2
        vmaxsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, CURL+32(%rsp)
        vmovsd  CURR+32(%rsp), %xmm2
        vmaxsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, CURR+32(%rsp)

        testq   %r15, %r15
        js      .Lnext

        # ---------- Riemann flux, face f = r15 ----------
        vmovsd  PREVR(%rsp), %xmm0
        vminsd  CURL(%rsp), %xmm0, %xmm0
        vminsd  PREVR+32(%rsp), %xmm0, %xmm0
        vminsd  CURL+32(%rsp), %xmm0, %xmm0
        vmovsd  TINY(%rsp), %xmm1
        vucomisd %xmm0, %xmm1
        ja      .Lzero

        vmovsd  PREVR(%rsp), %xmm0
        vmovsd  PREVR+8(%rsp), %xmm1
        vmovsd  PREVR+32(%rsp), %xmm2
        vmovsd  CURL(%rsp), %xmm3
        vmovsd  CURL+8(%rsp), %xmm4
        vmovsd  CURL+32(%rsp), %xmm5
        vmovsd  PREVR+40(%rsp), %xmm8
        vmulsd  %xmm2, %xmm8, %xmm8
        vdivsd  %xmm0, %xmm8, %xmm8
        vsqrtsd %xmm8, %xmm8, %xmm8
        vmovsd  CURL+40(%rsp), %xmm9
        vmulsd  %xmm5, %xmm9, %xmm9
        vdivsd  %xmm3, %xmm9, %xmm9
        vsqrtsd %xmm9, %xmm9, %xmm9
        vsubsd  %xmm8, %xmm1, %xmm10
        vsubsd  %xmm9, %xmm4, %xmm11
        vminsd  %xmm11, %xmm10, %xmm6
        vaddsd  %xmm8, %xmm1, %xmm10
        vaddsd  %xmm9, %xmm4, %xmm11
        vmaxsd  %xmm11, %xmm10, %xmm7
        vmovsd  %xmm6, SLV(%rsp)
        vmovsd  %xmm7, SRV(%rsp)

        UCALC   PREVR, %rsp, UL
        UCALC   CURL, %rsp, UR
        FCALC   PREVR, UL, FL
        FCALC   CURL, UR, FR

        vmovsd  SLV(%rsp), %xmm6
        vmovsd  SRV(%rsp), %xmm7
        vxorpd  %xmm8, %xmm8, %xmm8

        cmpq    $0, HYB(%rsp)
        je      .Lhllc
        cmpq    $0, (%rbx,%r15,8)
        jne     .Lhll
        cmpq    $0, 8(%rbx,%r15,8)
        je      .Lhllc
.Lhll:
        vucomisd %xmm8, %xmm6
        ja      .LuseFL
        vucomisd %xmm7, %xmm8
        ja      .LuseFR
        vsubsd  %xmm6, %xmm7, %xmm9
        vmulsd  %xmm6, %xmm7, %xmm10
        xorl    %eax, %eax
.Lhll_loop:
        vmulsd  FL(%rsp,%rax), %xmm7, %xmm0
        vmulsd  FR(%rsp,%rax), %xmm6, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  UR(%rsp,%rax), %xmm1
        vsubsd  UL(%rsp,%rax), %xmm1, %xmm1
        vmulsd  %xmm1, %xmm10, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vdivsd  %xmm9, %xmm0, %xmm0
        vmovsd  %xmm0, FBUF(%rsp,%rax)
        addq    $8, %rax
        cmpq    $40, %rax
        jne     .Lhll_loop
        jmp     .Lvisc

.Lhllc:
        vucomisd %xmm8, %xmm6
        jae     .LuseFL
        vucomisd %xmm7, %xmm8
        ja      .LuseFR
        vmovsd  PREVR(%rsp), %xmm0
        vmovsd  PREVR+8(%rsp), %xmm1
        vmovsd  PREVR+32(%rsp), %xmm2
        vmovsd  CURL(%rsp), %xmm3
        vmovsd  CURL+8(%rsp), %xmm4
        vmovsd  CURL+32(%rsp), %xmm5
        vsubsd  %xmm1, %xmm6, %xmm9
        vmulsd  %xmm9, %xmm0, %xmm9              # lm
        vsubsd  %xmm4, %xmm7, %xmm10
        vmulsd  %xmm10, %xmm3, %xmm10            # rm
        vmulsd  %xmm4, %xmm10, %xmm11
        vmulsd  %xmm1, %xmm9, %xmm12
        vsubsd  %xmm12, %xmm11, %xmm11
        vaddsd  %xmm2, %xmm11, %xmm11
        vsubsd  %xmm5, %xmm11, %xmm11
        vsubsd  %xmm9, %xmm10, %xmm12
        vdivsd  %xmm12, %xmm11, %xmm11           # qs
        vsubsd  %xmm1, %xmm11, %xmm12
        vmulsd  %xmm12, %xmm9, %xmm12
        vaddsd  %xmm2, %xmm12, %xmm12            # ps
        vucomisd %xmm8, %xmm11
        jae     .LK_L
        leaq    CURL(%rsp), %rax
        leaq    UR(%rsp), %rdx
        leaq    FR(%rsp), %rsi
        vmovapd %xmm7, %xmm13
        jmp     .LKdone
.LK_L:
        leaq    PREVR(%rsp), %rax
        leaq    UL(%rsp), %rdx
        leaq    FL(%rsp), %rsi
        vmovapd %xmm6, %xmm13
.LKdone:
        vsubsd  8(%rax), %xmm13, %xmm14          # nk
        vsubsd  %xmm11, %xmm13, %xmm15           # dk
        # 0
        vmulsd  (%rax), %xmm14, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vsubsd  (%rdx), %xmm0, %xmm1
        vmulsd  %xmm1, %xmm13, %xmm1
        vaddsd  (%rsi), %xmm1, %xmm1
        vmovsd  %xmm1, FBUF(%rsp)
        # 1
        vmulsd  %xmm11, %xmm0, %xmm0
        vsubsd  8(%rdx), %xmm0, %xmm1
        vmulsd  %xmm1, %xmm13, %xmm1
        vaddsd  8(%rsi), %xmm1, %xmm1
        vmovsd  %xmm1, FBUF+8(%rsp)
        # 2
        vmulsd  16(%rdx), %xmm14, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vsubsd  16(%rdx), %xmm0, %xmm1
        vmulsd  %xmm1, %xmm13, %xmm1
        vaddsd  16(%rsi), %xmm1, %xmm1
        vmovsd  %xmm1, FBUF+16(%rsp)
        # 3
        vmulsd  24(%rdx), %xmm14, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vsubsd  24(%rdx), %xmm0, %xmm1
        vmulsd  %xmm1, %xmm13, %xmm1
        vaddsd  24(%rsi), %xmm1, %xmm1
        vmovsd  %xmm1, FBUF+24(%rsp)
        # 4
        vmulsd  32(%rdx), %xmm14, %xmm0
        vmulsd  %xmm11, %xmm12, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  32(%rax), %xmm1
        vmulsd  8(%rax), %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vsubsd  32(%rdx), %xmm0, %xmm1
        vmulsd  %xmm1, %xmm13, %xmm1
        vaddsd  32(%rsi), %xmm1, %xmm1
        vmovsd  %xmm1, FBUF+32(%rsp)
        jmp     .Lvisc

.LuseFL:
        COPY5   FL
        jmp     .Lvisc
.LuseFR:
        COPY5   FR
        jmp     .Lvisc
.Lzero:
        vxorpd  %ymm0, %ymm0, %ymm0
        vmovups %ymm0, FBUF(%rsp)
        vmovsd  %xmm0, FBUF+32(%rsp)

.Lvisc:
        vmovsd  CVISC(%rsp), %xmm8
        vxorpd  %xmm9, %xmm9, %xmm9
        vucomisd %xmm9, %xmm8
        jne     .Ldov
        jp      .Ldov
        jmp     .Lstore
.Ldov:
        UCALC   -56, %r12, CA
        UCALC   0, %r12, CB
        vmovsd  8-56(%r12), %xmm8
        vsubsd  8(%r12), %xmm8, %xmm8
        vxorpd  %xmm9, %xmm9, %xmm9
        vmaxsd  %xmm9, %xmm8, %xmm8
        vmulsd  CVISC(%rsp), %xmm8, %xmm8        # nu
        xorl    %eax, %eax
.Lvl:
        vmovsd  CA(%rsp,%rax), %xmm0
        vsubsd  CB(%rsp,%rax), %xmm0, %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        vaddsd  FBUF(%rsp,%rax), %xmm0, %xmm0
        vmovsd  %xmm0, FBUF(%rsp,%rax)
        addq    $8, %rax
        cmpq    $40, %rax
        jne     .Lvl
.Lstore:
        vmovups FBUF(%rsp), %ymm0
        vmovups %ymm0, (%r14)
        vmovsd  FBUF+32(%rsp), %xmm0
        vmovsd  %xmm0, 32(%r14)
        addq    $40, %r14

.Lnext:
        vmovups CURR(%rsp), %ymm0
        vmovups %ymm0, PREVR(%rsp)
        vmovups CURR+32(%rsp), %ymm0
        vmovups %ymm0, PREVR+32(%rsp)
        addq    $56, %r12
        incq    %r15
        cmpq    %rbp, %r15
        jle     .Lcell

        vzeroupper
        addq    $FRAME, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   ni_faceflux, .-ni_faceflux

        .section .rodata
        .align  16
ABSM:   .quad   0x7fffffffffffffff, 0x7fffffffffffffff
C2:     .double 2.0
C3:     .double 3.0
C4:     .double 4.0
C5:     .double 5.0
C6:     .double 6.0
C7:     .double 7.0
C11:    .double 11.0
C1312:  .double 1.0833333333333333
C025:   .double 0.25
EPS36:  .double 1e-36
ONE:    .double 1.0
C01:    .double 0.1
C06:    .double 0.6
C03:    .double 0.3
HALF:   .double 0.5
TINY99: .double 1e-99
C085:   .double 0.85
C010:   .double 0.10
C075:   .double 0.75
C050:   .double 0.50
        .section .note.GNU-stack,"",@progbits
