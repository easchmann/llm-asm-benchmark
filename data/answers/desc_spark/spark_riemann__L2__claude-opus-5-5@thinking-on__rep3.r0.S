# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
#
# Arguments: rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
#            xmm0 = tiny, r9 = flux
#
# Stack frame layout (offsets from %rsp):
#   UL    0..39     UR    40..79     (U_R = U_L + 40)
#   FL   80..119    FR   120..159    (F   = U   + 80)
#   side L at 160:  rho 0, u 8, v 16, w 24, p 32, E 40, S 48
#   side R at 224:  same layout
#
# Registers kept for the whole loop:
#   r10 = face index f, xmm14 = 0.0, xmm15 = tiny

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function

# Fail the tiny test: jump to .Lzero if 0 < x < tiny.
.macro TINYCHK addr
        movsd   \addr, %xmm1
        ucomisd %xmm14, %xmm1          # x vs 0
        jbe     1f                     # x <= 0 or NaN: not tiny
        ucomisd %xmm1, %xmm15          # tiny vs x
        ja      .Lzero                 # tiny > x
1:
.endm

# Build U, F and the side record for one state; leave c in \creg.
# On exit xmm1 still holds u for this side.
.macro SIDE ptr, ub, fb, sb, creg
        movsd   0(\ptr), %xmm0         # rho
        movsd   8(\ptr), %xmm1         # u
        movsd   16(\ptr), %xmm2        # v
        movsd   24(\ptr), %xmm3        # w
        movsd   32(\ptr), %xmm4        # p
        movsd   %xmm0, \sb+0(%rsp)
        movsd   %xmm1, \sb+8(%rsp)
        movsd   %xmm2, \sb+16(%rsp)
        movsd   %xmm3, \sb+24(%rsp)
        movsd   %xmm4, \sb+32(%rsp)

        # sound speed: c = sqrt(gamma * p / rho)
        movsd   40(\ptr), %xmm5
        mulsd   %xmm4, %xmm5
        divsd   %xmm0, %xmm5
        sqrtsd  %xmm5, \creg

        # E = 0.5 * rho * |u|^2 + eps
        movapd  %xmm1, %xmm5
        mulsd   %xmm1, %xmm5
        movapd  %xmm2, %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        movapd  %xmm3, %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        movsd   .Lhalf(%rip), %xmm6
        mulsd   %xmm0, %xmm6
        mulsd   %xmm6, %xmm5
        addsd   48(\ptr), %xmm5
        movsd   %xmm5, \sb+40(%rsp)

        # conserved state U
        movsd   %xmm0, \ub+0(%rsp)
        movapd  %xmm0, %xmm6
        mulsd   %xmm1, %xmm6           # rho*u
        movsd   %xmm6, \ub+8(%rsp)
        movsd   %xmm6, \fb+0(%rsp)
        movapd  %xmm0, %xmm7
        mulsd   %xmm2, %xmm7
        movsd   %xmm7, \ub+16(%rsp)
        movapd  %xmm0, %xmm7
        mulsd   %xmm3, %xmm7
        movsd   %xmm7, \ub+24(%rsp)
        movsd   %xmm5, \ub+32(%rsp)

        # physical flux F
        movapd  %xmm6, %xmm7
        mulsd   %xmm1, %xmm7
        addsd   %xmm4, %xmm7
        movsd   %xmm7, \fb+8(%rsp)
        movapd  %xmm6, %xmm7
        mulsd   %xmm2, %xmm7
        movsd   %xmm7, \fb+16(%rsp)
        movapd  %xmm6, %xmm7
        mulsd   %xmm3, %xmm7
        movsd   %xmm7, \fb+24(%rsp)
        movapd  %xmm5, %xmm7
        addsd   %xmm4, %xmm7
        mulsd   %xmm1, %xmm7
        movsd   %xmm7, \fb+32(%rsp)
.endm

spark_riemann:
        pushq   %rbp
        movq    %rsp, %rbp
        subq    $288, %rsp

        movsd   %xmm0, %xmm15          # tiny
        xorpd   %xmm14, %xmm14         # 0.0
        xorq    %r10, %r10             # f = 0

.Lloop:
        imulq   $56, %r10, %rax
        leaq    (%rdx,%rax), %r11      # L = qp + 7*f
        leaq    56(%rsi,%rax), %rax    # R = qm + 7*(f+1)

        TINYCHK 0(%r11)
        TINYCHK 32(%r11)
        TINYCHK 0(%rax)
        TINYCHK 32(%rax)

        SIDE    %r11, 0, 80, 160, %xmm8
        movapd  %xmm1, %xmm10
        subsd   %xmm8, %xmm10          # uL - cL
        movapd  %xmm1, %xmm11
        addsd   %xmm8, %xmm11          # uL + cL

        SIDE    %rax, 40, 120, 224, %xmm9
        movapd  %xmm1, %xmm12
        subsd   %xmm9, %xmm12          # uR - cR
        minsd   %xmm10, %xmm12         # SL
        movapd  %xmm1, %xmm13
        addsd   %xmm9, %xmm13          # uR + cR
        maxsd   %xmm11, %xmm13         # SR
        movsd   %xmm12, 208(%rsp)
        movsd   %xmm13, 272(%rsp)

        # select solver
        testq   %r8, %r8
        jz      .Lhllc
        cmpq    $0, (%rcx,%r10,8)
        jne     .Lhlle
        cmpq    $0, 8(%rcx,%r10,8)
        jne     .Lhlle

.Lhllc:
        ucomisd %xmm14, %xmm12         # SL >= 0 ?
        jae     .LcopyFL

        movapd  %xmm12, %xmm2
        subsd   168(%rsp), %xmm2       # NL = SL - uL
        movapd  %xmm13, %xmm3
        subsd   232(%rsp), %xmm3       # NR = SR - uR

        # numerator of q*
        movsd   224(%rsp), %xmm4
        mulsd   232(%rsp), %xmm4
        mulsd   %xmm3, %xmm4           # rhoR uR NR
        movsd   160(%rsp), %xmm5
        mulsd   168(%rsp), %xmm5
        mulsd   %xmm2, %xmm5           # rhoL uL NL
        subsd   %xmm5, %xmm4
        addsd   192(%rsp), %xmm4       # + pL
        subsd   256(%rsp), %xmm4       # - pR

        # denominator of q*
        movsd   224(%rsp), %xmm5
        mulsd   %xmm3, %xmm5
        movsd   160(%rsp), %xmm6
        mulsd   %xmm2, %xmm6
        subsd   %xmm6, %xmm5
        divsd   %xmm5, %xmm4           # q*

        # p* = rhoL NL (q* - uL) + pL
        movsd   160(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        movapd  %xmm4, %xmm6
        subsd   168(%rsp), %xmm6
        mulsd   %xmm6, %xmm5
        addsd   192(%rsp), %xmm5       # p*

        ucomisd %xmm14, %xmm4          # q* >= 0 ?
        jae     .LuseL
        ucomisd %xmm14, %xmm13         # SR >= 0 ?
        jae     .LuseR
        jmp     .LcopyFR

.LuseL:
        leaq    160(%rsp), %rax
        leaq    0(%rsp), %r11
        jmp     .Lstar
.LuseR:
        leaq    224(%rsp), %rax
        leaq    40(%rsp), %r11

# Star-state flux: rax = side record, r11 = U (F at r11+80),
# xmm4 = q*, xmm5 = p*
.Lstar:
        movsd   48(%rax), %xmm6        # S
        movapd  %xmm6, %xmm7
        subsd   8(%rax), %xmm7         # N = S - u
        movapd  %xmm6, %xmm8
        subsd   %xmm4, %xmm8           # D = S - q*

        movsd   (%rax), %xmm9
        mulsd   %xmm7, %xmm9
        divsd   %xmm8, %xmm9           # U*0
        movapd  %xmm9, %xmm10
        mulsd   %xmm4, %xmm10          # U*1
        movsd   (%rax), %xmm11
        mulsd   16(%rax), %xmm11
        mulsd   %xmm7, %xmm11
        divsd   %xmm8, %xmm11          # U*2
        movsd   (%rax), %xmm12
        mulsd   24(%rax), %xmm12
        mulsd   %xmm7, %xmm12
        divsd   %xmm8, %xmm12          # U*3
        movsd   40(%rax), %xmm13
        mulsd   %xmm7, %xmm13          # E N
        movapd  %xmm5, %xmm0
        mulsd   %xmm4, %xmm0           # p* q*
        addsd   %xmm0, %xmm13
        movsd   32(%rax), %xmm0
        mulsd   8(%rax), %xmm0         # p u
        subsd   %xmm0, %xmm13
        divsd   %xmm8, %xmm13          # U*4

        # F + S (U* - U)
        subsd   0(%r11), %xmm9
        mulsd   %xmm6, %xmm9
        addsd   80(%r11), %xmm9
        movsd   %xmm9, 0(%r9)
        subsd   8(%r11), %xmm10
        mulsd   %xmm6, %xmm10
        addsd   88(%r11), %xmm10
        movsd   %xmm10, 8(%r9)
        subsd   16(%r11), %xmm11
        mulsd   %xmm6, %xmm11
        addsd   96(%r11), %xmm11
        movsd   %xmm11, 16(%r9)
        subsd   24(%r11), %xmm12
        mulsd   %xmm6, %xmm12
        addsd   104(%r11), %xmm12
        movsd   %xmm12, 24(%r9)
        subsd   32(%r11), %xmm13
        mulsd   %xmm6, %xmm13
        addsd   112(%r11), %xmm13
        movsd   %xmm13, 32(%r9)
        jmp     .Lnext

.Lhlle:
        ucomisd %xmm14, %xmm12         # SL > 0 ?
        ja      .LcopyFL
        ucomisd %xmm13, %xmm14         # 0 > SR ?
        ja      .LcopyFR
        movapd  %xmm13, %xmm0
        subsd   %xmm12, %xmm0          # SR - SL
        movapd  %xmm13, %xmm1
        mulsd   %xmm12, %xmm1          # SR * SL
        .irp k, 0, 8, 16, 24, 32
        movsd   80+\k(%rsp), %xmm2
        mulsd   %xmm13, %xmm2          # SR FL
        movsd   120+\k(%rsp), %xmm3
        mulsd   %xmm12, %xmm3          # SL FR
        subsd   %xmm3, %xmm2
        movsd   40+\k(%rsp), %xmm3
        subsd   \k(%rsp), %xmm3        # UR - UL
        mulsd   %xmm1, %xmm3
        addsd   %xmm3, %xmm2
        divsd   %xmm0, %xmm2
        movsd   %xmm2, \k(%r9)
        .endr
        jmp     .Lnext

.LcopyFL:
        .irp k, 0, 8, 16, 24, 32
        movsd   80+\k(%rsp), %xmm0
        movsd   %xmm0, \k(%r9)
        .endr
        jmp     .Lnext

.LcopyFR:
        .irp k, 0, 8, 16, 24, 32
        movsd   120+\k(%rsp), %xmm0
        movsd   %xmm0, \k(%r9)
        .endr
        jmp     .Lnext

.Lzero:
        movsd   %xmm14, 0(%r9)
        movsd   %xmm14, 8(%r9)
        movsd   %xmm14, 16(%r9)
        movsd   %xmm14, 24(%r9)
        movsd   %xmm14, 32(%r9)

.Lnext:
        addq    $40, %r9
        incq    %r10
        cmpq    %rdi, %r10
        jle     .Lloop                 # f <= n

        leave
        ret
        .size   spark_riemann, .-spark_riemann

        .section .rodata
        .align  8
.Lhalf:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
