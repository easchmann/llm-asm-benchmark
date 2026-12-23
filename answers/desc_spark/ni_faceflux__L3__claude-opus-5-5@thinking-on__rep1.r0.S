# ni_faceflux - x86-64 SysV, GNU as, AT&T syntax
#
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres,
#                  double cvisc, double *flux)
#
# Stack frame layout (offsets from %rsp):
#   0   tiny          8   smalldens     16  smallpres     24  cvisc
#   32  1-coef
#   48  Lst[7]  (left-face state of current cell)
#   112 Rst[7]  (right-face state of current cell)
#   176 prevR[7](right-face state of previous cell)
#   240 FL[5]   280 FR[5]   320 UL[5]   360 UR[5]
#   400 cL      408 cR

        .text
        .globl  ni_faceflux
        .type   ni_faceflux, @function

# per-side physical quantities: state at src(%rsp) -> U at su, F at fu, sound speed at cs
.macro SIDE src, su, fu, cs
        movsd   \src+0(%rsp), %xmm0
        movsd   \src+8(%rsp), %xmm1
        movsd   \src+16(%rsp), %xmm2
        movsd   \src+24(%rsp), %xmm3
        movsd   \src+32(%rsp), %xmm4
        movsd   \src+40(%rsp), %xmm5
        movapd  %xmm5, %xmm6
        mulsd   %xmm4, %xmm6
        divsd   %xmm0, %xmm6
        sqrtsd  %xmm6, %xmm6
        movsd   %xmm6, \cs(%rsp)
        movsd   %xmm0, \su+0(%rsp)
        movapd  %xmm0, %xmm7
        mulsd   %xmm1, %xmm7
        movsd   %xmm7, \su+8(%rsp)
        movapd  %xmm0, %xmm8
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, \su+16(%rsp)
        movapd  %xmm0, %xmm9
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, \su+24(%rsp)
        movapd  %xmm1, %xmm10
        mulsd   %xmm1, %xmm10
        movapd  %xmm2, %xmm11
        mulsd   %xmm2, %xmm11
        addsd   %xmm11, %xmm10
        movapd  %xmm3, %xmm11
        mulsd   %xmm3, %xmm11
        addsd   %xmm11, %xmm10
        movapd  %xmm0, %xmm11
        mulsd   .LHALF(%rip), %xmm11
        mulsd   %xmm10, %xmm11
        addsd   \src+48(%rsp), %xmm11
        movsd   %xmm11, \su+32(%rsp)
        movsd   %xmm7, \fu+0(%rsp)
        movapd  %xmm7, %xmm12
        mulsd   %xmm1, %xmm12
        addsd   %xmm4, %xmm12
        movsd   %xmm12, \fu+8(%rsp)
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, \fu+16(%rsp)
        mulsd   %xmm1, %xmm9
        movsd   %xmm9, \fu+24(%rsp)
        addsd   %xmm4, %xmm11
        mulsd   %xmm1, %xmm11
        movsd   %xmm11, \fu+32(%rsp)
.endm

ni_faceflux:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $456, %rsp

        movsd   %xmm0, 0(%rsp)
        movsd   %xmm1, 8(%rsp)
        movsd   %xmm2, 16(%rsp)
        movsd   %xmm3, 24(%rsp)
        movq    %rdi, %r12              # n
        movq    %rsi, %r13              # q
        movq    %rdx, %r14              # shock
        movq    %rcx, %r15              # hybrid
        movq    %r8, %rbx               # flux (running pointer)

        movq    $-1, %rbp               # cell c
        leaq    112(%r13), %r9          # pointer to cell -1

.Lcell:
        # ---------------- flattening ----------------
        movsd   88(%r9), %xmm0          # p[c+1]
        subsd   -24(%r9), %xmm0         # - p[c-1]
        andpd   .LABSM(%rip), %xmm0     # d
        movsd   144(%r9), %xmm1         # p[c+2]
        subsd   -80(%r9), %xmm1         # - p[c-2]
        andpd   .LABSM(%rip), %xmm1
        maxsd   .LE99(%rip), %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2            # b
        movsd   40(%r9), %xmm3
        mulsd   32(%r9), %xmm3
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4            # z
        movsd   .LONE(%rip), %xmm15
        movsd   64(%r9), %xmm5          # u[c+1]
        ucomisd 8(%r9), %xmm5
        jae     .Lnoflat
        movsd   .LC085(%rip), %xmm6
        subsd   %xmm2, %xmm6
        divsd   .LC01(%rip), %xmm6
        xorpd   %xmm7, %xmm7
        maxsd   %xmm7, %xmm6
        minsd   .LONE(%rip), %xmm6
        movsd   .LC075(%rip), %xmm7
        subsd   %xmm4, %xmm7
        divsd   .LHALF(%rip), %xmm7
        minsd   .LONE(%rip), %xmm7
        maxsd   %xmm7, %xmm6
        minsd   .LONE(%rip), %xmm6
        movapd  %xmm6, %xmm15
.Lnoflat:
        movsd   .LONE(%rip), %xmm0
        subsd   %xmm15, %xmm0
        movsd   %xmm0, 32(%rsp)

        # ---------------- reconstruction ----------------
        xorl    %eax, %eax
        movq    %r9, %r10
.Lvar:
        movsd   -112(%r10), %xmm0
        movsd   -56(%r10), %xmm1
        movsd   0(%r10), %xmm2
        movsd   56(%r10), %xmm3
        movsd   112(%r10), %xmm4

        # b1
        movapd  %xmm1, %xmm8
        addsd   %xmm1, %xmm8
        movapd  %xmm0, %xmm5
        subsd   %xmm8, %xmm5
        addsd   %xmm2, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .LC1312(%rip), %xmm5
        movapd  %xmm1, %xmm8
        mulsd   .LC4(%rip), %xmm8
        movapd  %xmm0, %xmm9
        subsd   %xmm8, %xmm9
        movapd  %xmm2, %xmm8
        mulsd   .LC3(%rip), %xmm8
        addsd   %xmm8, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   .LC025(%rip), %xmm9
        addsd   %xmm9, %xmm5
        # b2
        movapd  %xmm2, %xmm8
        addsd   %xmm2, %xmm8
        movapd  %xmm1, %xmm6
        subsd   %xmm8, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LC1312(%rip), %xmm6
        movapd  %xmm1, %xmm9
        subsd   %xmm3, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   .LC025(%rip), %xmm9
        addsd   %xmm9, %xmm6
        # b3
        movapd  %xmm3, %xmm8
        addsd   %xmm3, %xmm8
        movapd  %xmm2, %xmm7
        subsd   %xmm8, %xmm7
        addsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .LC1312(%rip), %xmm7
        movapd  %xmm2, %xmm9
        mulsd   .LC3(%rip), %xmm9
        movapd  %xmm3, %xmm8
        mulsd   .LC4(%rip), %xmm8
        subsd   %xmm8, %xmm9
        addsd   %xmm4, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   .LC025(%rip), %xmm9
        addsd   %xmm9, %xmm7
        # tau and c_k
        movapd  %xmm5, %xmm10
        subsd   %xmm7, %xmm10
        andpd   .LABSM(%rip), %xmm10
        addsd   .LE36(%rip), %xmm5
        movapd  %xmm10, %xmm8
        divsd   %xmm5, %xmm8
        addsd   .LONE(%rip), %xmm8
        movapd  %xmm8, %xmm5            # c1
        addsd   .LE36(%rip), %xmm6
        movapd  %xmm10, %xmm8
        divsd   %xmm6, %xmm8
        addsd   .LONE(%rip), %xmm8
        movapd  %xmm8, %xmm6            # c2
        addsd   .LE36(%rip), %xmm7
        movapd  %xmm10, %xmm8
        divsd   %xmm7, %xmm8
        addsd   .LONE(%rip), %xmm8
        movapd  %xmm8, %xmm7            # c3

        # right-face value
        movapd  %xmm5, %xmm8
        mulsd   .LC01(%rip), %xmm8
        movapd  %xmm6, %xmm9
        mulsd   .LC06(%rip), %xmm9
        movapd  %xmm7, %xmm10
        mulsd   .LC03(%rip), %xmm10
        movapd  %xmm8, %xmm11
        addsd   %xmm9, %xmm11
        addsd   %xmm10, %xmm11
        divsd   %xmm11, %xmm8
        divsd   %xmm11, %xmm9
        divsd   %xmm11, %xmm10
        # p1 = (2s0 - 7s1 + 11s2)/6
        movapd  %xmm0, %xmm12
        addsd   %xmm0, %xmm12
        movapd  %xmm1, %xmm13
        mulsd   .LC7(%rip), %xmm13
        subsd   %xmm13, %xmm12
        movapd  %xmm2, %xmm13
        mulsd   .LC11(%rip), %xmm13
        addsd   %xmm13, %xmm12
        divsd   .LC6(%rip), %xmm12
        mulsd   %xmm12, %xmm8
        # p2 = (-s1 + 5s2 + 2s3)/6
        movapd  %xmm2, %xmm12
        mulsd   .LC5(%rip), %xmm12
        subsd   %xmm1, %xmm12
        movapd  %xmm3, %xmm13
        addsd   %xmm3, %xmm13
        addsd   %xmm13, %xmm12
        divsd   .LC6(%rip), %xmm12
        mulsd   %xmm12, %xmm9
        addsd   %xmm9, %xmm8
        # p3 = (2s2 + 5s3 - s4)/6
        movapd  %xmm2, %xmm12
        addsd   %xmm2, %xmm12
        movapd  %xmm3, %xmm13
        mulsd   .LC5(%rip), %xmm13
        addsd   %xmm13, %xmm12
        subsd   %xmm4, %xmm12
        divsd   .LC6(%rip), %xmm12
        mulsd   %xmm12, %xmm10
        addsd   %xmm10, %xmm8
        movapd  %xmm8, %xmm14           # R

        # left-face value
        movapd  %xmm5, %xmm8
        mulsd   .LC03(%rip), %xmm8
        movapd  %xmm6, %xmm9
        mulsd   .LC06(%rip), %xmm9
        movapd  %xmm7, %xmm10
        mulsd   .LC01(%rip), %xmm10
        movapd  %xmm8, %xmm11
        addsd   %xmm9, %xmm11
        addsd   %xmm10, %xmm11
        divsd   %xmm11, %xmm8
        divsd   %xmm11, %xmm9
        divsd   %xmm11, %xmm10
        # q1 = (-s0 + 5s1 + 2s2)/6
        movapd  %xmm1, %xmm12
        mulsd   .LC5(%rip), %xmm12
        subsd   %xmm0, %xmm12
        movapd  %xmm2, %xmm13
        addsd   %xmm2, %xmm13
        addsd   %xmm13, %xmm12
        divsd   .LC6(%rip), %xmm12
        mulsd   %xmm12, %xmm8
        # q2 = (2s1 + 5s2 - s3)/6
        movapd  %xmm1, %xmm12
        addsd   %xmm1, %xmm12
        movapd  %xmm2, %xmm13
        mulsd   .LC5(%rip), %xmm13
        addsd   %xmm13, %xmm12
        subsd   %xmm3, %xmm12
        divsd   .LC6(%rip), %xmm12
        mulsd   %xmm12, %xmm9
        addsd   %xmm9, %xmm8
        # q3 = (11s2 - 7s3 + 2s4)/6
        movapd  %xmm2, %xmm12
        mulsd   .LC11(%rip), %xmm12
        movapd  %xmm3, %xmm13
        mulsd   .LC7(%rip), %xmm13
        subsd   %xmm13, %xmm12
        movapd  %xmm4, %xmm13
        addsd   %xmm4, %xmm13
        addsd   %xmm13, %xmm12
        divsd   .LC6(%rip), %xmm12
        mulsd   %xmm12, %xmm10
        addsd   %xmm10, %xmm8           # L

        # mixing with cell value
        mulsd   %xmm15, %xmm14
        movapd  %xmm2, %xmm12
        mulsd   32(%rsp), %xmm12
        addsd   %xmm12, %xmm14
        mulsd   %xmm15, %xmm8
        movapd  %xmm2, %xmm12
        mulsd   32(%rsp), %xmm12
        addsd   %xmm12, %xmm8
        # monotonicity check
        movapd  %xmm14, %xmm12
        subsd   %xmm2, %xmm12
        movapd  %xmm2, %xmm13
        subsd   %xmm8, %xmm13
        mulsd   %xmm13, %xmm12
        xorpd   %xmm13, %xmm13
        ucomisd %xmm13, %xmm12
        ja      .Lkeep
        movapd  %xmm2, %xmm14
        movapd  %xmm2, %xmm8
.Lkeep:
        movsd   %xmm8, 48(%rsp,%rax,8)
        movsd   %xmm14, 112(%rsp,%rax,8)
        addq    $8, %r10
        incq    %rax
        cmpq    $7, %rax
        jl      .Lvar

        # floors
        movsd   48(%rsp), %xmm0
        maxsd   8(%rsp), %xmm0
        movsd   %xmm0, 48(%rsp)
        movsd   112(%rsp), %xmm0
        maxsd   8(%rsp), %xmm0
        movsd   %xmm0, 112(%rsp)
        movsd   80(%rsp), %xmm0
        maxsd   16(%rsp), %xmm0
        movsd   %xmm0, 80(%rsp)
        movsd   144(%rsp), %xmm0
        maxsd   16(%rsp), %xmm0
        movsd   %xmm0, 144(%rsp)

        testq   %rbp, %rbp
        js      .Lnoface

        # ---------------- Riemann solver at face f = c ----------------
        movsd   176(%rsp), %xmm0
        minsd   48(%rsp), %xmm0
        minsd   208(%rsp), %xmm0
        minsd   80(%rsp), %xmm0
        ucomisd 0(%rsp), %xmm0
        jb      .Lzero

        SIDE    176, 320, 240, 400
        SIDE    48, 360, 280, 408

        movsd   184(%rsp), %xmm14
        subsd   400(%rsp), %xmm14
        movsd   56(%rsp), %xmm0
        subsd   408(%rsp), %xmm0
        minsd   %xmm0, %xmm14           # SL
        movsd   184(%rsp), %xmm15
        addsd   400(%rsp), %xmm15
        movsd   56(%rsp), %xmm0
        addsd   408(%rsp), %xmm0
        maxsd   %xmm0, %xmm15           # SR
        xorpd   %xmm13, %xmm13

        testq   %r15, %r15
        jz      .Lhllc
        cmpq    $0, (%r14,%rbp,8)
        jne     .Lhll
        cmpq    $0, 8(%r14,%rbp,8)
        je      .Lhllc
.Lhll:
        ucomisd %xmm13, %xmm14
        ja      .LcopyFL
        ucomisd %xmm13, %xmm15
        jb      .LcopyFR
        movapd  %xmm15, %xmm12
        subsd   %xmm14, %xmm12          # SR-SL
        movapd  %xmm15, %xmm11
        mulsd   %xmm14, %xmm11          # SR*SL
        xorl    %eax, %eax
.Lhllk:
        movsd   240(%rsp,%rax,8), %xmm0
        mulsd   %xmm15, %xmm0
        movsd   280(%rsp,%rax,8), %xmm1
        mulsd   %xmm14, %xmm1
        subsd   %xmm1, %xmm0
        movsd   360(%rsp,%rax,8), %xmm2
        subsd   320(%rsp,%rax,8), %xmm2
        mulsd   %xmm11, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm12, %xmm0
        movsd   %xmm0, (%rbx,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jl      .Lhllk
        jmp     .Lvisc

.Lhllc:
        ucomisd %xmm13, %xmm14
        jae     .LcopyFL
        ucomisd %xmm13, %xmm15
        jb      .LcopyFR
        movapd  %xmm14, %xmm0
        subsd   184(%rsp), %xmm0
        mulsd   176(%rsp), %xmm0        # mL
        movapd  %xmm15, %xmm1
        subsd   56(%rsp), %xmm1
        mulsd   48(%rsp), %xmm1         # mR
        movapd  %xmm1, %xmm2
        mulsd   56(%rsp), %xmm2
        movapd  %xmm0, %xmm3
        mulsd   184(%rsp), %xmm3
        subsd   %xmm3, %xmm2
        addsd   208(%rsp), %xmm2
        subsd   80(%rsp), %xmm2
        movapd  %xmm1, %xmm3
        subsd   %xmm0, %xmm3
        divsd   %xmm3, %xmm2            # qs
        movapd  %xmm2, %xmm4
        subsd   184(%rsp), %xmm4
        mulsd   %xmm0, %xmm4
        addsd   208(%rsp), %xmm4        # ps
        ucomisd %xmm13, %xmm2
        jb      .Lright
        leaq    176(%rsp), %rdi
        leaq    320(%rsp), %rsi
        leaq    240(%rsp), %rdx
        movapd  %xmm14, %xmm5
        jmp     .Lstar
.Lright:
        leaq    48(%rsp), %rdi
        leaq    360(%rsp), %rsi
        leaq    280(%rsp), %rdx
        movapd  %xmm15, %xmm5
.Lstar:
        movapd  %xmm5, %xmm6
        subsd   8(%rdi), %xmm6          # k = S - u
        movapd  %xmm5, %xmm7
        subsd   %xmm2, %xmm7            # d = S - qs
        movsd   (%rdi), %xmm8
        mulsd   %xmm6, %xmm8
        divsd   %xmm7, %xmm8            # star0
        movapd  %xmm8, %xmm9
        mulsd   %xmm2, %xmm9            # star1
        movsd   16(%rsi), %xmm10
        mulsd   %xmm6, %xmm10
        divsd   %xmm7, %xmm10           # star2
        movsd   24(%rsi), %xmm11
        mulsd   %xmm6, %xmm11
        divsd   %xmm7, %xmm11           # star3
        movsd   32(%rsi), %xmm12
        mulsd   %xmm6, %xmm12
        movapd  %xmm4, %xmm0
        mulsd   %xmm2, %xmm0
        addsd   %xmm0, %xmm12
        movsd   32(%rdi), %xmm0
        mulsd   8(%rdi), %xmm0
        subsd   %xmm0, %xmm12
        divsd   %xmm7, %xmm12           # star4

        subsd   (%rsi), %xmm8
        mulsd   %xmm5, %xmm8
        addsd   (%rdx), %xmm8
        movsd   %xmm8, 0(%rbx)
        subsd   8(%rsi), %xmm9
        mulsd   %xmm5, %xmm9
        addsd   8(%rdx), %xmm9
        movsd   %xmm9, 8(%rbx)
        subsd   16(%rsi), %xmm10
        mulsd   %xmm5, %xmm10
        addsd   16(%rdx), %xmm10
        movsd   %xmm10, 16(%rbx)
        subsd   24(%rsi), %xmm11
        mulsd   %xmm5, %xmm11
        addsd   24(%rdx), %xmm11
        movsd   %xmm11, 24(%rbx)
        subsd   32(%rsi), %xmm12
        mulsd   %xmm5, %xmm12
        addsd   32(%rdx), %xmm12
        movsd   %xmm12, 32(%rbx)
        jmp     .Lvisc

.LcopyFL:
        movsd   240(%rsp), %xmm0
        movsd   %xmm0, 0(%rbx)
        movsd   248(%rsp), %xmm0
        movsd   %xmm0, 8(%rbx)
        movsd   256(%rsp), %xmm0
        movsd   %xmm0, 16(%rbx)
        movsd   264(%rsp), %xmm0
        movsd   %xmm0, 24(%rbx)
        movsd   272(%rsp), %xmm0
        movsd   %xmm0, 32(%rbx)
        jmp     .Lvisc
.LcopyFR:
        movsd   280(%rsp), %xmm0
        movsd   %xmm0, 0(%rbx)
        movsd   288(%rsp), %xmm0
        movsd   %xmm0, 8(%rbx)
        movsd   296(%rsp), %xmm0
        movsd   %xmm0, 16(%rbx)
        movsd   304(%rsp), %xmm0
        movsd   %xmm0, 24(%rbx)
        movsd   312(%rsp), %xmm0
        movsd   %xmm0, 32(%rbx)
        jmp     .Lvisc
.Lzero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%rbx)
        movsd   %xmm0, 8(%rbx)
        movsd   %xmm0, 16(%rbx)
        movsd   %xmm0, 24(%rbx)
        movsd   %xmm0, 32(%rbx)

        # ---------------- artificial viscosity ----------------
.Lvisc:
        movsd   24(%rsp), %xmm15
        xorpd   %xmm13, %xmm13
        ucomisd %xmm13, %xmm15
        je      .Lvdone
        movsd   -48(%r9), %xmm0
        subsd   8(%r9), %xmm0
        maxsd   %xmm13, %xmm0
        mulsd   %xmm15, %xmm0           # nu
        # cell A = f-1
        movsd   -56(%r9), %xmm1
        movsd   -48(%r9), %xmm2
        movsd   -40(%r9), %xmm3
        movsd   -32(%r9), %xmm4
        movapd  %xmm1, %xmm5
        mulsd   %xmm2, %xmm5
        movapd  %xmm1, %xmm6
        mulsd   %xmm3, %xmm6
        movapd  %xmm1, %xmm7
        mulsd   %xmm4, %xmm7
        mulsd   %xmm2, %xmm2
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm2
        movapd  %xmm1, %xmm8
        mulsd   %xmm2, %xmm8
        mulsd   .LHALF(%rip), %xmm8
        addsd   -8(%r9), %xmm8
        # cell B = f
        movsd   0(%r9), %xmm9
        movsd   8(%r9), %xmm2
        movsd   16(%r9), %xmm3
        movsd   24(%r9), %xmm4
        movapd  %xmm9, %xmm10
        mulsd   %xmm2, %xmm10
        movapd  %xmm9, %xmm11
        mulsd   %xmm3, %xmm11
        movapd  %xmm9, %xmm12
        mulsd   %xmm4, %xmm12
        mulsd   %xmm2, %xmm2
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm2
        movapd  %xmm9, %xmm14
        mulsd   %xmm2, %xmm14
        mulsd   .LHALF(%rip), %xmm14
        addsd   48(%r9), %xmm14

        subsd   %xmm9, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   0(%rbx), %xmm1
        movsd   %xmm1, 0(%rbx)
        subsd   %xmm10, %xmm5
        mulsd   %xmm0, %xmm5
        addsd   8(%rbx), %xmm5
        movsd   %xmm5, 8(%rbx)
        subsd   %xmm11, %xmm6
        mulsd   %xmm0, %xmm6
        addsd   16(%rbx), %xmm6
        movsd   %xmm6, 16(%rbx)
        subsd   %xmm12, %xmm7
        mulsd   %xmm0, %xmm7
        addsd   24(%rbx), %xmm7
        movsd   %xmm7, 24(%rbx)
        subsd   %xmm14, %xmm8
        mulsd   %xmm0, %xmm8
        addsd   32(%rbx), %xmm8
        movsd   %xmm8, 32(%rbx)
.Lvdone:
        addq    $40, %rbx

.Lnoface:
        # prevR <- Rst
        movsd   112(%rsp), %xmm0
        movsd   %xmm0, 176(%rsp)
        movsd   120(%rsp), %xmm0
        movsd   %xmm0, 184(%rsp)
        movsd   128(%rsp), %xmm0
        movsd   %xmm0, 192(%rsp)
        movsd   136(%rsp), %xmm0
        movsd   %xmm0, 200(%rsp)
        movsd   144(%rsp), %xmm0
        movsd   %xmm0, 208(%rsp)
        movsd   152(%rsp), %xmm0
        movsd   %xmm0, 216(%rsp)
        movsd   160(%rsp), %xmm0
        movsd   %xmm0, 224(%rsp)

        incq    %rbp
        addq    $56, %r9
        cmpq    %r12, %rbp
        jle     .Lcell

        addq    $456, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   ni_faceflux, .-ni_faceflux

        .section .rodata
        .align  16
.LABSM:  .quad  0x7fffffffffffffff, 0x7fffffffffffffff
.LONE:   .quad  0x3ff0000000000000
.LHALF:  .quad  0x3fe0000000000000
.LC025:  .quad  0x3fd0000000000000
.LC01:   .quad  0x3fb999999999999a
.LC03:   .quad  0x3fd3333333333333
.LC06:   .quad  0x3fe3333333333333
.LC075:  .quad  0x3fe8000000000000
.LC085:  .quad  0x3feb333333333333
.LC1312: .quad  0x3ff1555555555555
.LC3:    .double 3.0
.LC4:    .double 4.0
.LC5:    .double 5.0
.LC6:    .double 6.0
.LC7:    .double 7.0
.LC11:   .double 11.0
.LE36:   .double 1e-36
.LE99:   .double 1e-99

        .section .note.GNU-stack,"",@progbits
