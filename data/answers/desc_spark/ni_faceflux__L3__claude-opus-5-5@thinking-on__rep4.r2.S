# ni_faceflux - x86-64 System V, GNU as (AT&T syntax)
#
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres,
#                  double cvisc, double *flux)
#
# Stack frame layout (relative to %rsp after prologue):
#   0   tiny
#   8   smalldens
#   16  smallpres
#   24  cvisc
#   32  WL[7]  (right-face state of cell f-1)
#   96  WR[7]  (left-face state of cell f)
#   160 UL[5]  conserved left
#   200 FL[5]  flux left
#   240 UR[5]  conserved right
#   280 FR[5]  flux right
#   320 cL
#   328 cR

        .section .rodata
        .align 16
.LABS:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LC1:     .double 1.0
.LC1312:  .double 1.0833333333333333       # 13/12
.LC025:   .double 0.25
.LC05:    .double 0.5
.LC3:     .double 3.0
.LC4:     .double 4.0
.LC5:     .double 5.0
.LC6:     .double 6.0
.LC7:     .double 7.0
.LC11:    .double 11.0
.LC01:    .double 0.1
.LC03:    .double 0.3
.LC06:    .double 0.6
.LCEPS:   .double 1.0e-36
.LC1M99:  .double 1.0e-99
.LC085:   .double 0.85
.LC075:   .double 0.75
.LC010:   .double 0.10
.LC050:   .double 0.50

        .text

.macro SIDE W, U, F, C
        movsd   \W(%rsp), %xmm0            # rho
        movsd   \W+8(%rsp), %xmm1          # u
        movsd   \W+16(%rsp), %xmm2         # v
        movsd   \W+24(%rsp), %xmm3         # w
        movsd   \W+32(%rsp), %xmm4         # p
        movsd   \W+40(%rsp), %xmm5         # gamma
        mulsd   %xmm4, %xmm5
        divsd   %xmm0, %xmm5
        sqrtsd  %xmm5, %xmm5
        movsd   %xmm5, \C(%rsp)
        movsd   %xmm0, \U(%rsp)
        movapd  %xmm0, %xmm6
        mulsd   %xmm1, %xmm6               # rho u
        movsd   %xmm6, \U+8(%rsp)
        movapd  %xmm0, %xmm7
        mulsd   %xmm2, %xmm7               # rho v
        movsd   %xmm7, \U+16(%rsp)
        movapd  %xmm0, %xmm8
        mulsd   %xmm3, %xmm8               # rho w
        movsd   %xmm8, \U+24(%rsp)
        movapd  %xmm1, %xmm9
        mulsd   %xmm1, %xmm9
        movapd  %xmm2, %xmm10
        mulsd   %xmm2, %xmm10
        addsd   %xmm10, %xmm9
        movapd  %xmm3, %xmm10
        mulsd   %xmm3, %xmm10
        addsd   %xmm10, %xmm9
        mulsd   %xmm0, %xmm9
        mulsd   .LC05(%rip), %xmm9
        addsd   \W+48(%rsp), %xmm9         # E
        movsd   %xmm9, \U+32(%rsp)
        movsd   %xmm6, \F(%rsp)
        movapd  %xmm6, %xmm10
        mulsd   %xmm1, %xmm10
        addsd   %xmm4, %xmm10
        movsd   %xmm10, \F+8(%rsp)
        movapd  %xmm7, %xmm10
        mulsd   %xmm1, %xmm10
        movsd   %xmm10, \F+16(%rsp)
        movapd  %xmm8, %xmm10
        mulsd   %xmm1, %xmm10
        movsd   %xmm10, \F+24(%rsp)
        movapd  %xmm9, %xmm10
        addsd   %xmm4, %xmm10
        mulsd   %xmm1, %xmm10
        movsd   %xmm10, \F+32(%rsp)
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
        subq    $344, %rsp

        movsd   %xmm0, 0(%rsp)
        movsd   %xmm1, 8(%rsp)
        movsd   %xmm2, 16(%rsp)
        movsd   %xmm3, 24(%rsp)
        movq    %rdi, %r12                 # n
        movq    %rsi, %r13                 # q
        movq    %rdx, %r14                 # shock
        movq    %rcx, %r15                 # hybrid
        movq    %r8, %rbx                  # flux pointer (current face)
        xorl    %ebp, %ebp                 # f = 0

.Lface:
        xorl    %r11d, %r11d               # side: 0 -> cell f-1, 1 -> cell f
.Lcell:
        leaq    2(%rbp,%r11), %r9
        imulq   $56, %r9, %r9
        addq    %r13, %r9                  # pointer to cell c
        leaq    32(%rsp), %r10
        testq   %r11, %r11
        jz      1f
        leaq    96(%rsp), %r10
1:
        # ---------- flattening ----------
        movsd   88(%r9), %xmm0             # P(c+1)
        subsd   -24(%r9), %xmm0            # - P(c-1)
        andpd   .LABS(%rip), %xmm0         # d
        movsd   144(%r9), %xmm1            # P(c+2)
        subsd   -80(%r9), %xmm1            # - P(c-2)
        andpd   .LABS(%rip), %xmm1
        maxsd   .LC1M99(%rip), %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2               # b
        movsd   40(%r9), %xmm3
        mulsd   32(%r9), %xmm3             # gamma*P
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4               # z
        movsd   .LC1(%rip), %xmm15
        movsd   64(%r9), %xmm5             # u(c+1)
        ucomisd 8(%r9), %xmm5
        jae     2f
        movsd   .LC085(%rip), %xmm6
        subsd   %xmm2, %xmm6
        divsd   .LC010(%rip), %xmm6
        xorpd   %xmm7, %xmm7
        maxsd   %xmm7, %xmm6
        minsd   .LC1(%rip), %xmm6
        movsd   .LC075(%rip), %xmm7
        subsd   %xmm4, %xmm7
        divsd   .LC050(%rip), %xmm7
        minsd   .LC1(%rip), %xmm7
        maxsd   %xmm7, %xmm6
        minsd   .LC1(%rip), %xmm6
        movapd  %xmm6, %xmm15
2:
        movsd   .LC1(%rip), %xmm14
        subsd   %xmm15, %xmm14             # 1 - coef

        # ---------- reconstruction ----------
        xorl    %eax, %eax
.Lvar:
        movsd   -112(%r9,%rax,8), %xmm0
        movsd   -56(%r9,%rax,8), %xmm1
        movsd   (%r9,%rax,8), %xmm2
        movsd   56(%r9,%rax,8), %xmm3
        movsd   112(%r9,%rax,8), %xmm4

        # b1 -> xmm5
        movapd  %xmm1, %xmm8
        addsd   %xmm8, %xmm8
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

        # b2 -> xmm6
        movapd  %xmm2, %xmm8
        addsd   %xmm8, %xmm8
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

        # b3 -> xmm7
        movapd  %xmm3, %xmm8
        addsd   %xmm8, %xmm8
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

        # tau
        movapd  %xmm5, %xmm8
        subsd   %xmm7, %xmm8
        andpd   .LABS(%rip), %xmm8

        # c1, c2, c3
        addsd   .LCEPS(%rip), %xmm5
        movapd  %xmm8, %xmm9
        divsd   %xmm5, %xmm9
        addsd   .LC1(%rip), %xmm9
        movapd  %xmm9, %xmm5
        addsd   .LCEPS(%rip), %xmm6
        movapd  %xmm8, %xmm9
        divsd   %xmm6, %xmm9
        addsd   .LC1(%rip), %xmm9
        movapd  %xmm9, %xmm6
        addsd   .LCEPS(%rip), %xmm7
        movapd  %xmm8, %xmm9
        divsd   %xmm7, %xmm9
        addsd   .LC1(%rip), %xmm9
        movapd  %xmm9, %xmm7

        # right-face weights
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

        # p1
        movapd  %xmm0, %xmm12
        addsd   %xmm12, %xmm12
        movapd  %xmm1, %xmm13
        mulsd   .LC7(%rip), %xmm13
        subsd   %xmm13, %xmm12
        movapd  %xmm2, %xmm13
        mulsd   .LC11(%rip), %xmm13
        addsd   %xmm13, %xmm12
        divsd   .LC6(%rip), %xmm12
        mulsd   %xmm8, %xmm12
        # p2
        movapd  %xmm2, %xmm13
        mulsd   .LC5(%rip), %xmm13
        subsd   %xmm1, %xmm13
        movapd  %xmm3, %xmm11
        addsd   %xmm11, %xmm11
        addsd   %xmm11, %xmm13
        divsd   .LC6(%rip), %xmm13
        mulsd   %xmm9, %xmm13
        addsd   %xmm13, %xmm12
        # p3
        movapd  %xmm2, %xmm13
        addsd   %xmm13, %xmm13
        movapd  %xmm3, %xmm11
        mulsd   .LC5(%rip), %xmm11
        addsd   %xmm11, %xmm13
        subsd   %xmm4, %xmm13
        divsd   .LC6(%rip), %xmm13
        mulsd   %xmm10, %xmm13
        addsd   %xmm13, %xmm12             # right value

        # left-face weights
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

        # q1
        movapd  %xmm1, %xmm5
        mulsd   .LC5(%rip), %xmm5
        subsd   %xmm0, %xmm5
        movapd  %xmm2, %xmm13
        addsd   %xmm13, %xmm13
        addsd   %xmm13, %xmm5
        divsd   .LC6(%rip), %xmm5
        mulsd   %xmm8, %xmm5
        # q2
        movapd  %xmm1, %xmm6
        addsd   %xmm6, %xmm6
        movapd  %xmm2, %xmm13
        mulsd   .LC5(%rip), %xmm13
        addsd   %xmm13, %xmm6
        subsd   %xmm3, %xmm6
        divsd   .LC6(%rip), %xmm6
        mulsd   %xmm9, %xmm6
        addsd   %xmm6, %xmm5
        # q3
        movapd  %xmm2, %xmm6
        mulsd   .LC11(%rip), %xmm6
        movapd  %xmm3, %xmm13
        mulsd   .LC7(%rip), %xmm13
        subsd   %xmm13, %xmm6
        movapd  %xmm4, %xmm13
        addsd   %xmm13, %xmm13
        addsd   %xmm13, %xmm6
        divsd   .LC6(%rip), %xmm6
        mulsd   %xmm10, %xmm6
        addsd   %xmm6, %xmm5               # left value

        # mix with cell value
        mulsd   %xmm15, %xmm12
        movapd  %xmm14, %xmm13
        mulsd   %xmm2, %xmm13
        addsd   %xmm13, %xmm12
        mulsd   %xmm15, %xmm5
        movapd  %xmm14, %xmm13
        mulsd   %xmm2, %xmm13
        addsd   %xmm13, %xmm5

        # monotonicity
        movapd  %xmm12, %xmm6
        subsd   %xmm2, %xmm6
        movapd  %xmm2, %xmm7
        subsd   %xmm5, %xmm7
        mulsd   %xmm7, %xmm6
        xorpd   %xmm7, %xmm7
        ucomisd %xmm7, %xmm6
        ja      3f
        movapd  %xmm2, %xmm12
        movapd  %xmm2, %xmm5
3:
        testq   %r11, %r11
        jnz     4f
        movsd   %xmm12, (%r10,%rax,8)
        jmp     5f
4:
        movsd   %xmm5, (%r10,%rax,8)
5:
        incq    %rax
        cmpq    $7, %rax
        jb      .Lvar

        # floors
        movsd   (%r10), %xmm0
        maxsd   8(%rsp), %xmm0
        movsd   %xmm0, (%r10)
        movsd   32(%r10), %xmm0
        maxsd   16(%rsp), %xmm0
        movsd   %xmm0, 32(%r10)

        incq    %r11
        cmpq    $2, %r11
        jb      .Lcell

        # ---------- Riemann solver ----------
        movsd   32(%rsp), %xmm0
        minsd   96(%rsp), %xmm0
        minsd   64(%rsp), %xmm0
        minsd   128(%rsp), %xmm0
        ucomisd 0(%rsp), %xmm0
        jb      .Lzero

        SIDE    32, 160, 200, 320
        SIDE    96, 240, 280, 328

        movsd   40(%rsp), %xmm0
        subsd   320(%rsp), %xmm0
        movsd   104(%rsp), %xmm1
        subsd   328(%rsp), %xmm1
        minsd   %xmm1, %xmm0
        movapd  %xmm0, %xmm12              # SL
        movsd   40(%rsp), %xmm0
        addsd   320(%rsp), %xmm0
        movsd   104(%rsp), %xmm1
        addsd   328(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movapd  %xmm0, %xmm13              # SR

        xorpd   %xmm0, %xmm0
        testq   %r15, %r15
        jz      .Lhllc
        cmpq    $0, (%r14,%rbp,8)
        jne     .Lhll
        cmpq    $0, 8(%r14,%rbp,8)
        jne     .Lhll
        jmp     .Lhllc

.Lhll:
        ucomisd %xmm0, %xmm12
        ja      .LcopyFL
        ucomisd %xmm0, %xmm13
        jb      .LcopyFR
        movapd  %xmm13, %xmm14
        mulsd   %xmm12, %xmm14             # SR*SL
        movapd  %xmm13, %xmm15
        subsd   %xmm12, %xmm15             # SR-SL
        xorl    %eax, %eax
6:
        movsd   200(%rsp,%rax,8), %xmm0
        mulsd   %xmm13, %xmm0
        movsd   280(%rsp,%rax,8), %xmm1
        mulsd   %xmm12, %xmm1
        subsd   %xmm1, %xmm0
        movsd   240(%rsp,%rax,8), %xmm2
        subsd   160(%rsp,%rax,8), %xmm2
        mulsd   %xmm14, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm15, %xmm0
        movsd   %xmm0, (%rbx,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jb      6b
        jmp     .Lvisc

.Lhllc:
        ucomisd %xmm0, %xmm12
        jae     .LcopyFL
        ucomisd %xmm0, %xmm13
        jb      .LcopyFR
        movapd  %xmm12, %xmm0
        subsd   40(%rsp), %xmm0
        mulsd   32(%rsp), %xmm0            # mL
        movapd  %xmm13, %xmm1
        subsd   104(%rsp), %xmm1
        mulsd   96(%rsp), %xmm1            # mR
        movapd  %xmm1, %xmm2
        mulsd   104(%rsp), %xmm2
        movapd  %xmm0, %xmm3
        mulsd   40(%rsp), %xmm3
        subsd   %xmm3, %xmm2
        addsd   64(%rsp), %xmm2
        subsd   128(%rsp), %xmm2
        movapd  %xmm1, %xmm3
        subsd   %xmm0, %xmm3
        divsd   %xmm3, %xmm2               # qs
        movapd  %xmm2, %xmm4
        subsd   40(%rsp), %xmm4
        mulsd   %xmm0, %xmm4
        addsd   64(%rsp), %xmm4            # ps
        xorpd   %xmm5, %xmm5
        ucomisd %xmm5, %xmm2
        jae     7f
        leaq    96(%rsp), %r9
        leaq    240(%rsp), %r10
        leaq    280(%rsp), %r11
        movapd  %xmm13, %xmm11
        jmp     8f
7:
        leaq    32(%rsp), %r9
        leaq    160(%rsp), %r10
        leaq    200(%rsp), %r11
        movapd  %xmm12, %xmm11
8:
        movapd  %xmm11, %xmm6
        subsd   8(%r9), %xmm6              # k = S - u
        movapd  %xmm11, %xmm7
        subsd   %xmm2, %xmm7               # d = S - qs
        movsd   (%r9), %xmm8
        mulsd   %xmm6, %xmm8
        divsd   %xmm7, %xmm8               # star0
        movapd  %xmm8, %xmm9
        mulsd   %xmm2, %xmm9               # star1
        movsd   16(%r10), %xmm10
        mulsd   %xmm6, %xmm10
        divsd   %xmm7, %xmm10              # star2
        movsd   24(%r10), %xmm3
        mulsd   %xmm6, %xmm3
        divsd   %xmm7, %xmm3               # star3
        movsd   32(%r10), %xmm14
        mulsd   %xmm6, %xmm14
        movapd  %xmm4, %xmm15
        mulsd   %xmm2, %xmm15
        addsd   %xmm15, %xmm14
        movsd   32(%r9), %xmm15
        mulsd   8(%r9), %xmm15
        subsd   %xmm15, %xmm14
        divsd   %xmm7, %xmm14              # star4

        subsd   (%r10), %xmm8
        mulsd   %xmm11, %xmm8
        addsd   (%r11), %xmm8
        movsd   %xmm8, (%rbx)
        subsd   8(%r10), %xmm9
        mulsd   %xmm11, %xmm9
        addsd   8(%r11), %xmm9
        movsd   %xmm9, 8(%rbx)
        subsd   16(%r10), %xmm10
        mulsd   %xmm11, %xmm10
        addsd   16(%r11), %xmm10
        movsd   %xmm10, 16(%rbx)
        subsd   24(%r10), %xmm3
        mulsd   %xmm11, %xmm3
        addsd   24(%r11), %xmm3
        movsd   %xmm3, 24(%rbx)
        subsd   32(%r10), %xmm14
        mulsd   %xmm11, %xmm14
        addsd   32(%r11), %xmm14
        movsd   %xmm14, 32(%rbx)
        jmp     .Lvisc

.LcopyFL:
        leaq    200(%rsp), %r10
        jmp     .Lcopy
.LcopyFR:
        leaq    280(%rsp), %r10
.Lcopy:
        movsd   (%r10), %xmm0
        movsd   %xmm0, (%rbx)
        movsd   8(%r10), %xmm0
        movsd   %xmm0, 8(%rbx)
        movsd   16(%r10), %xmm0
        movsd   %xmm0, 16(%rbx)
        movsd   24(%r10), %xmm0
        movsd   %xmm0, 24(%rbx)
        movsd   32(%r10), %xmm0
        movsd   %xmm0, 32(%rbx)
        jmp     .Lvisc

.Lzero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, (%rbx)
        movsd   %xmm0, 8(%rbx)
        movsd   %xmm0, 16(%rbx)
        movsd   %xmm0, 24(%rbx)
        movsd   %xmm0, 32(%rbx)

        # ---------- viscosity ----------
.Lvisc:
        movsd   24(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        je      .Lnext
        leaq    2(%rbp), %rax
        imulq   $56, %rax, %rax
        addq    %r13, %rax                 # A = cell f-1
        leaq    56(%rax), %rcx             # B = cell f
        movsd   8(%rax), %xmm2
        subsd   8(%rcx), %xmm2
        maxsd   %xmm1, %xmm2
        mulsd   %xmm0, %xmm2               # nu

        # conserved A -> xmm3..xmm7
        movsd   (%rax), %xmm3
        movsd   8(%rax), %xmm4
        mulsd   %xmm3, %xmm4
        movsd   16(%rax), %xmm5
        mulsd   %xmm3, %xmm5
        movsd   24(%rax), %xmm6
        mulsd   %xmm3, %xmm6
        movsd   8(%rax), %xmm7
        mulsd   %xmm7, %xmm7
        movsd   16(%rax), %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        movsd   24(%rax), %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        mulsd   %xmm3, %xmm7
        mulsd   .LC05(%rip), %xmm7
        addsd   48(%rax), %xmm7

        # conserved B -> xmm8..xmm12
        movsd   (%rcx), %xmm8
        movsd   8(%rcx), %xmm9
        mulsd   %xmm8, %xmm9
        movsd   16(%rcx), %xmm10
        mulsd   %xmm8, %xmm10
        movsd   24(%rcx), %xmm11
        mulsd   %xmm8, %xmm11
        movsd   8(%rcx), %xmm12
        mulsd   %xmm12, %xmm12
        movsd   16(%rcx), %xmm13
        mulsd   %xmm13, %xmm13
        addsd   %xmm13, %xmm12
        movsd   24(%rcx), %xmm13
        mulsd   %xmm13, %xmm13
        addsd   %xmm13, %xmm12
        mulsd   %xmm8, %xmm12
        mulsd   .LC05(%rip), %xmm12
        addsd   48(%rcx), %xmm12

        subsd   %xmm8, %xmm3
        mulsd   %xmm2, %xmm3
        addsd   (%rbx), %xmm3
        movsd   %xmm3, (%rbx)
        subsd   %xmm9, %xmm4
        mulsd   %xmm2, %xmm4
        addsd   8(%rbx), %xmm4
        movsd   %xmm4, 8(%rbx)
        subsd   %xmm10, %xmm5
        mulsd   %xmm2, %xmm5
        addsd   16(%rbx), %xmm5
        movsd   %xmm5, 16(%rbx)
        subsd   %xmm11, %xmm6
        mulsd   %xmm2, %xmm6
        addsd   24(%rbx), %xmm6
        movsd   %xmm6, 24(%rbx)
        subsd   %xmm12, %xmm7
        mulsd   %xmm2, %xmm7
        addsd   32(%rbx), %xmm7
        movsd   %xmm7, 32(%rbx)

.Lnext:
        addq    $40, %rbx
        incq    %rbp
        cmpq    %r12, %rbp
        jle     .Lface

        addq    $344, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   ni_faceflux, .-ni_faceflux

        .section .note.GNU-stack,"",@progbits
