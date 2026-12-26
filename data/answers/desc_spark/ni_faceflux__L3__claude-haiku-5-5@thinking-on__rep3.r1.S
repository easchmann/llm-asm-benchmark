# ni_faceflux - x86-64 System V, GNU as (AT&T), SSE2 only, no calls.
#
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres,
#                  double cvisc, double *flux)
#
# Register use:
#   rbx = q, r12 = shock, rbp = hybrid, r13 = &flux[5f], r14 = n, r15 = f
#   rdi,rsi,rdx,rcx,r8,xmm0-3 are read once at entry.
#
# Stack frame (rsp-relative), see .equ block below.

	.text
	.globl ni_faceflux
	.type ni_faceflux, @function

# ---------------- frame layout ----------------
	.equ QL,     0          # left  face state (7 doubles)  : cell f-1, right face
	.equ QR,     56         # right face state (7 doubles)  : cell f,   left face
	.equ TINY,   112
	.equ SDEN,   120
	.equ SPRS,   128
	.equ CVIS,   136
	.equ COEF,   144
	.equ OMC,    152
	.equ KOFS,   160        # k loop index (0 or 1)
	.equ RVAL,   168
	.equ LVAL,   176
	.equ CLs,    184
	.equ CRs,    192
	.equ ELs,    200
	.equ ERs,    208
	.equ SLs,    216
	.equ SRs,    224
	.equ FLs,    232        # 5 doubles
	.equ FRs,    272        # 5 doubles
	.equ ULs,    312        # 5 doubles
	.equ URs,    352        # 5 doubles
	.equ MS0,    392
	.equ MS1,    400
	.equ MS2,    408
	.equ MS3,    416
	.equ MS4,    424
	.equ MS5,    432
	.equ RES,    440        # 5 doubles
	.equ VA,     480        # 5 doubles
	.equ VB,     520        # 5 doubles
	.equ FRAME,  568        # 568 = 8 mod 16 (keeps 16-byte alignment after pushes)

# ---------------- macros ----------------

# Primitive -> conserved (U) and physical flux (F) for one side, plus sound speed & energy.
#   qo : state base offset (0 = left state, 56 = right state)
#   cs : slot for sound speed, es : slot for total energy
#   uc : slot base for U[0..4], fc : slot base for F[0..4]
.macro PREP qo, cs, es, uc, fc
	movsd \qo+40(%rsp), %xmm0          # gamma
	mulsd \qo+32(%rsp), %xmm0          # gamma*p
	divsd \qo+0(%rsp), %xmm0           # gamma*p/rho
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, \cs(%rsp)             # sound speed
	movsd \qo+8(%rsp), %xmm0           # u
	mulsd %xmm0, %xmm0
	movsd \qo+16(%rsp), %xmm1          # v
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd \qo+24(%rsp), %xmm1          # w
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd \qo+0(%rsp), %xmm0           # rho*(u^2+v^2+w^2)
	mulsd K05(%rip), %xmm0             # 0.5*rho*(...)
	addsd \qo+48(%rsp), %xmm0          # + internal energy
	movsd %xmm0, \es(%rsp)             # E
	# conserved vector
	movsd \qo+0(%rsp), %xmm2           # rho
	movsd %xmm2, \uc+0(%rsp)
	movsd \qo+8(%rsp), %xmm3           # u
	movapd %xmm2, %xmm4
	mulsd %xmm3, %xmm4                 # rho u
	movsd %xmm4, \uc+8(%rsp)
	movsd \qo+16(%rsp), %xmm5          # v
	movapd %xmm2, %xmm6
	mulsd %xmm5, %xmm6                 # rho v
	movsd %xmm6, \uc+16(%rsp)
	movsd \qo+24(%rsp), %xmm7          # w
	mulsd %xmm7, %xmm2                 # rho w
	movsd %xmm2, \uc+24(%rsp)
	movsd \es(%rsp), %xmm0
	movsd %xmm0, \uc+32(%rsp)          # E
	# physical flux
	movsd %xmm4, \fc+0(%rsp)           # rho u
	movapd %xmm4, %xmm8
	mulsd %xmm3, %xmm8                 # rho u^2
	addsd \qo+32(%rsp), %xmm8          # + p
	movsd %xmm8, \fc+8(%rsp)
	movapd %xmm6, %xmm8
	mulsd %xmm3, %xmm8                 # rho v u
	movsd %xmm8, \fc+16(%rsp)
	movsd \uc+24(%rsp), %xmm8          # rho w
	mulsd %xmm3, %xmm8                 # rho w u
	movsd %xmm8, \fc+24(%rsp)
	movsd \es(%rsp), %xmm8
	addsd \qo+32(%rsp), %xmm8          # E + p
	mulsd %xmm3, %xmm8                 # (E+p) u
	movsd %xmm8, \fc+32(%rsp)
.endm

# RES = HLL flux component at byte offset \o (uses MS0 = SR*SL, MS1 = SR-SL)
.macro HLLI o
	movsd SRs(%rsp), %xmm0
	mulsd FLs+\o(%rsp), %xmm0          # SR*FL
	movsd SLs(%rsp), %xmm1
	mulsd FRs+\o(%rsp), %xmm1          # SL*FR
	subsd %xmm1, %xmm0
	movsd URs+\o(%rsp), %xmm2
	subsd ULs+\o(%rsp), %xmm2          # UR-UL
	mulsd MS0(%rsp), %xmm2             # SR*SL*(UR-UL)
	addsd %xmm2, %xmm0
	divsd MS1(%rsp), %xmm0
	movsd %xmm0, RES+\o(%rsp)
.endm

# HLLC star-state flux for one side.
#   qo   : state base offset of that side
#   Ssym : slot for S, Usym : conserved slot base, Fsym : flux slot base, Esym : energy slot
.macro HLLCSIDE qo, Ssym, Usym, Fsym, Esym
	movsd \Ssym(%rsp), %xmm0
	subsd \qo+8(%rsp), %xmm0           # k = S - u
	movsd \Ssym(%rsp), %xmm1
	subsd MS4(%rsp), %xmm1             # d = S - qs
	movapd %xmm0, %xmm2
	divsd %xmm1, %xmm2                 # k/d
	movsd \qo+0(%rsp), %xmm3
	mulsd %xmm2, %xmm3                 # star0 = rho k/d
	movapd %xmm3, %xmm4
	mulsd MS4(%rsp), %xmm4             # star1 = star0*qs
	movapd %xmm3, %xmm5
	mulsd \qo+16(%rsp), %xmm5          # star2 = star0*v
	movapd %xmm3, %xmm6
	mulsd \qo+24(%rsp), %xmm6          # star3 = star0*w
	movsd \Esym(%rsp), %xmm7
	mulsd %xmm0, %xmm7                 # E*k
	movsd MS5(%rsp), %xmm8
	mulsd MS4(%rsp), %xmm8             # ps*qs
	addsd %xmm8, %xmm7                 # E k + ps qs
	movsd \qo+32(%rsp), %xmm8
	mulsd \qo+8(%rsp), %xmm8           # p*u
	subsd %xmm8, %xmm7                 # - p u
	divsd %xmm1, %xmm7                 # star4
	movsd \Ssym(%rsp), %xmm0           # S
	# flux_i = F_i + S*(star_i - U_i)
	movapd %xmm3, %xmm9
	subsd \Usym+0(%rsp), %xmm9
	mulsd %xmm0, %xmm9
	addsd \Fsym+0(%rsp), %xmm9
	movsd %xmm9, RES+0(%rsp)
	movapd %xmm4, %xmm9
	subsd \Usym+8(%rsp), %xmm9
	mulsd %xmm0, %xmm9
	addsd \Fsym+8(%rsp), %xmm9
	movsd %xmm9, RES+8(%rsp)
	movapd %xmm5, %xmm9
	subsd \Usym+16(%rsp), %xmm9
	mulsd %xmm0, %xmm9
	addsd \Fsym+16(%rsp), %xmm9
	movsd %xmm9, RES+16(%rsp)
	movapd %xmm6, %xmm9
	subsd \Usym+24(%rsp), %xmm9
	mulsd %xmm0, %xmm9
	addsd \Fsym+24(%rsp), %xmm9
	movsd %xmm9, RES+24(%rsp)
	movapd %xmm7, %xmm9
	subsd \Usym+32(%rsp), %xmm9
	mulsd %xmm0, %xmm9
	addsd \Fsym+32(%rsp), %xmm9
	movsd %xmm9, RES+32(%rsp)
.endm

# RES[0..4] = flux slot base \src
.macro COPY5 src
	movsd \src+0(%rsp), %xmm0
	movsd %xmm0, RES+0(%rsp)
	movsd \src+8(%rsp), %xmm0
	movsd %xmm0, RES+8(%rsp)
	movsd \src+16(%rsp), %xmm0
	movsd %xmm0, RES+16(%rsp)
	movsd \src+24(%rsp), %xmm0
	movsd %xmm0, RES+24(%rsp)
	movsd \src+32(%rsp), %xmm0
	movsd %xmm0, RES+32(%rsp)
.endm

# Conserved vector of raw cell (base rbx+rax+disp) into slot base dst.
.macro CONS disp, dst
	movsd \disp+0(%rbx,%rax,1), %xmm2     # rho
	movsd \disp+8(%rbx,%rax,1), %xmm3     # u
	movsd \disp+16(%rbx,%rax,1), %xmm5    # v
	movsd \disp+24(%rbx,%rax,1), %xmm7    # w
	movsd %xmm2, \dst+0(%rsp)
	movapd %xmm2, %xmm4
	mulsd %xmm3, %xmm4
	movsd %xmm4, \dst+8(%rsp)
	movapd %xmm2, %xmm4
	mulsd %xmm5, %xmm4
	movsd %xmm4, \dst+16(%rsp)
	movapd %xmm2, %xmm4
	mulsd %xmm7, %xmm4
	movsd %xmm4, \dst+24(%rsp)
	movapd %xmm3, %xmm8
	mulsd %xmm3, %xmm8
	movapd %xmm5, %xmm9
	mulsd %xmm5, %xmm9
	addsd %xmm9, %xmm8
	movapd %xmm7, %xmm9
	mulsd %xmm7, %xmm9
	addsd %xmm9, %xmm8
	mulsd %xmm2, %xmm8                    # rho*(u^2+v^2+w^2)
	mulsd K05(%rip), %xmm8
	addsd \disp+48(%rbx,%rax,1), %xmm8    # + e
	movsd %xmm8, \dst+32(%rsp)
.endm

# RES_o += nu*(VA_o - VB_o)
.macro VISI o
	movsd VA+\o(%rsp), %xmm2
	subsd VB+\o(%rsp), %xmm2
	mulsd %xmm0, %xmm2
	addsd RES+\o(%rsp), %xmm2
	movsd %xmm2, RES+\o(%rsp)
.endm

# ---------------- entry ----------------
ni_faceflux:
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $FRAME, %rsp

	movq %rdi, %r14                    # n
	movq %rsi, %rbx                    # q
	movq %rdx, %r12                    # shock
	movq %rcx, %rbp                    # hybrid
	movq %r8, %r13                     # flux
	movsd %xmm0, TINY(%rsp)
	movsd %xmm1, SDEN(%rsp)
	movsd %xmm2, SPRS(%rsp)
	movsd %xmm3, CVIS(%rsp)
	xorl %r15d, %r15d                  # f = 0

# ---------------- loop over faces ----------------
.Lface:
	# ---- steps 1+2: flattening and reconstruction for cells f-1 (k=0) and f (k=1)
	movq $0, KOFS(%rsp)
.Lkloop:
	movq KOFS(%rsp), %rax
	leaq 2(%r15,%rax,1), %rax          # f + 2 + k  (= c + 3)
	imulq $56, %rax, %r10              # r10 = byte offset of cell c

	# flattening coefficient for cell c
	movsd 88(%rbx,%r10,1), %xmm8       # p(c+1)
	subsd -24(%rbx,%r10,1), %xmm8      # - p(c-1)
	andpd ABSM(%rip), %xmm8            # d
	movsd 144(%rbx,%r10,1), %xmm9      # p(c+2)
	subsd -80(%rbx,%r10,1), %xmm9      # - p(c-2)
	andpd ABSM(%rip), %xmm9
	maxsd K1EM99(%rip), %xmm9          # den >= 1e-99
	movapd %xmm8, %xmm10
	divsd %xmm9, %xmm10                # b = d/den
	movsd 40(%rbx,%r10,1), %xmm11      # gamma(c)
	mulsd 32(%rbx,%r10,1), %xmm11      # gamma*p(c)
	movapd %xmm8, %xmm12
	divsd %xmm11, %xmm12               # z = d/(gamma p)
	movsd 64(%rbx,%r10,1), %xmm13      # u(c+1)
	ucomisd 8(%rbx,%r10,1), %xmm13     # compare with u(c)
	jae .Lcoef1                        # not (u(c+1) < u(c)) -> coef = 1
	movsd K085(%rip), %xmm14
	subsd %xmm10, %xmm14
	divsd K010(%rip), %xmm14           # (0.85-b)/0.10
	xorpd %xmm15, %xmm15
	maxsd %xmm15, %xmm14
	minsd K1(%rip), %xmm14             # clamped 0..1
	movsd K075(%rip), %xmm13
	subsd %xmm12, %xmm13
	divsd K05(%rip), %xmm13            # (0.75-z)/0.50
	minsd K1(%rip), %xmm13             # capped at 1
	maxsd %xmm13, %xmm14
	minsd K1(%rip), %xmm14             # coef
	jmp .Lcoefdone
.Lcoef1:
	movsd K1(%rip), %xmm14
.Lcoefdone:
	movsd %xmm14, COEF(%rsp)
	movsd K1(%rip), %xmm15
	subsd %xmm14, %xmm15
	movsd %xmm15, OMC(%rsp)            # 1 - coef

	xorl %r11d, %r11d                  # v byte offset (0..48)
.Lvloop:
	leaq (%r10,%r11,1), %rdx
	movsd -112(%rbx,%rdx,1), %xmm0     # s0 (cell c-2)
	movsd -56(%rbx,%rdx,1), %xmm1      # s1
	movsd (%rbx,%rdx,1), %xmm2         # s2
	movsd 56(%rbx,%rdx,1), %xmm3       # s3
	movsd 112(%rbx,%rdx,1), %xmm4      # s4

	# a1 = s0-2s1+s2 (xmm6), a2 = s0-4s1+3s2 (xmm8)
	movapd %xmm1, %xmm5
	addsd %xmm1, %xmm5                 # 2 s1
	movapd %xmm0, %xmm6
	subsd %xmm5, %xmm6
	addsd %xmm2, %xmm6                 # a1
	movapd %xmm1, %xmm7
	addsd %xmm1, %xmm7                 # 2 s1
	addsd %xmm7, %xmm7                 # 4 s1
	movapd %xmm0, %xmm8
	subsd %xmm7, %xmm8                 # s0 - 4 s1
	movapd %xmm2, %xmm9
	addsd %xmm2, %xmm9                 # 2 s2
	addsd %xmm2, %xmm9                 # 3 s2
	addsd %xmm9, %xmm8                 # a2
	mulsd %xmm6, %xmm6
	mulsd K1312(%rip), %xmm6
	mulsd %xmm8, %xmm8
	mulsd K025(%rip), %xmm8
	addsd %xmm8, %xmm6                 # b1 (xmm6)

	# e1 = s1-2s2+s3 (xmm8), e2 = s1-s3 (xmm7)
	movapd %xmm2, %xmm7
	addsd %xmm2, %xmm7                 # 2 s2
	movapd %xmm1, %xmm8
	subsd %xmm7, %xmm8                 # s1 - 2 s2
	addsd %xmm3, %xmm8                 # e1
	movapd %xmm1, %xmm7
	subsd %xmm3, %xmm7                 # e2
	mulsd %xmm8, %xmm8
	mulsd K1312(%rip), %xmm8
	mulsd %xmm7, %xmm7
	mulsd K025(%rip), %xmm7
	addsd %xmm7, %xmm8                 # b2 (xmm8)

	# g1 = s2-2s3+s4 (xmm10), g2 = 3s2-4s3+s4 (xmm7)
	movapd %xmm3, %xmm9
	addsd %xmm3, %xmm9                 # 2 s3
	movapd %xmm2, %xmm10
	subsd %xmm9, %xmm10                # s2 - 2 s3
	addsd %xmm4, %xmm10                # g1
	movapd %xmm3, %xmm9
	addsd %xmm3, %xmm9                 # 2 s3
	addsd %xmm9, %xmm9                 # 4 s3
	movapd %xmm2, %xmm7
	addsd %xmm2, %xmm7                 # 2 s2
	addsd %xmm2, %xmm7                 # 3 s2
	subsd %xmm9, %xmm7                 # 3 s2 - 4 s3
	addsd %xmm4, %xmm7                 # g2
	mulsd %xmm10, %xmm10
	mulsd K1312(%rip), %xmm10
	mulsd %xmm7, %xmm7
	mulsd K025(%rip), %xmm7
	addsd %xmm7, %xmm10                # b3 (xmm10)

	# tau = |b1 - b3| (xmm9)
	movapd %xmm6, %xmm9
	subsd %xmm10, %xmm9
	andpd ABSM(%rip), %xmm9
	# c1 (xmm12), c2 (xmm13), c3 (xmm14)
	movapd %xmm6, %xmm11
	addsd K1E36(%rip), %xmm11
	movapd %xmm9, %xmm12
	divsd %xmm11, %xmm12
	addsd K1(%rip), %xmm12
	movapd %xmm8, %xmm11
	addsd K1E36(%rip), %xmm11
	movapd %xmm9, %xmm13
	divsd %xmm11, %xmm13
	addsd K1(%rip), %xmm13
	movapd %xmm10, %xmm11
	addsd K1E36(%rip), %xmm11
	movapd %xmm9, %xmm14
	divsd %xmm11, %xmm14
	addsd K1(%rip), %xmm14

	# right-face n1 (xmm5), n2 (xmm6), n3 (xmm7)
	movapd %xmm0, %xmm5
	addsd %xmm0, %xmm5                 # 2 s0
	movapd %xmm1, %xmm6
	mulsd K7(%rip), %xmm6              # 7 s1
	subsd %xmm6, %xmm5                 # 2s0 - 7s1
	movapd %xmm2, %xmm6
	mulsd K11(%rip), %xmm6             # 11 s2
	addsd %xmm6, %xmm5                 # n1
	movapd %xmm2, %xmm6
	mulsd K5(%rip), %xmm6              # 5 s2
	subsd %xmm1, %xmm6                 # 5s2 - s1
	movapd %xmm3, %xmm7
	addsd %xmm3, %xmm7                 # 2 s3
	addsd %xmm7, %xmm6                 # n2
	movapd %xmm3, %xmm7
	mulsd K5(%rip), %xmm7              # 5 s3
	movapd %xmm2, %xmm8
	addsd %xmm2, %xmm8                 # 2 s2
	addsd %xmm8, %xmm7                 # 2s2 + 5s3
	subsd %xmm4, %xmm7                 # n3
	# right weights: 0.1c1, 0.6c2, 0.3c3 (xmm8,9,10), sum (xmm11)
	movapd %xmm12, %xmm8
	mulsd K01(%rip), %xmm8
	movapd %xmm13, %xmm9
	mulsd K06(%rip), %xmm9
	movapd %xmm14, %xmm10
	mulsd K03(%rip), %xmm10
	movapd %xmm8, %xmm11
	addsd %xmm9, %xmm11
	addsd %xmm10, %xmm11
	mulsd %xmm8, %xmm5
	mulsd %xmm9, %xmm6
	mulsd %xmm10, %xmm7
	addsd %xmm6, %xmm5
	addsd %xmm7, %xmm5
	mulsd K6(%rip), %xmm11
	divsd %xmm11, %xmm5                # R
	movsd %xmm5, RVAL(%rsp)

	# left-face m1 (xmm5), m2 (xmm6), m3 (xmm7)
	movapd %xmm1, %xmm5
	mulsd K5(%rip), %xmm5              # 5 s1
	subsd %xmm0, %xmm5                 # 5s1 - s0
	movapd %xmm2, %xmm8
	addsd %xmm2, %xmm8                 # 2 s2
	addsd %xmm8, %xmm5                 # m1
	movapd %xmm1, %xmm6
	addsd %xmm1, %xmm6                 # 2 s1
	movapd %xmm2, %xmm8
	mulsd K5(%rip), %xmm8              # 5 s2
	addsd %xmm8, %xmm6
	subsd %xmm3, %xmm6                 # m2
	movapd %xmm2, %xmm7
	mulsd K11(%rip), %xmm7             # 11 s2
	movapd %xmm3, %xmm8
	mulsd K7(%rip), %xmm8              # 7 s3
	subsd %xmm8, %xmm7
	movapd %xmm4, %xmm8
	addsd %xmm4, %xmm8                 # 2 s4
	addsd %xmm8, %xmm7                 # m3
	# left weights: 0.3c1, 0.6c2, 0.1c3 (xmm8,9,10), sum (xmm11)
	movapd %xmm12, %xmm8
	mulsd K03(%rip), %xmm8
	movapd %xmm13, %xmm9
	mulsd K06(%rip), %xmm9
	movapd %xmm14, %xmm10
	mulsd K01(%rip), %xmm10
	movapd %xmm8, %xmm11
	addsd %xmm9, %xmm11
	addsd %xmm10, %xmm11
	mulsd %xmm8, %xmm5
	mulsd %xmm9, %xmm6
	mulsd %xmm10, %xmm7
	addsd %xmm6, %xmm5
	addsd %xmm7, %xmm5
	mulsd K6(%rip), %xmm11
	divsd %xmm11, %xmm5                # L
	movsd %xmm5, LVAL(%rsp)

	# mix with cell value: coef*x + (1-coef)*s2
	movsd RVAL(%rsp), %xmm5
	mulsd COEF(%rsp), %xmm5
	movapd %xmm2, %xmm6
	mulsd OMC(%rsp), %xmm6
	addsd %xmm6, %xmm5                 # Rm
	movsd LVAL(%rsp), %xmm7
	mulsd COEF(%rsp), %xmm7
	movapd %xmm2, %xmm6
	mulsd OMC(%rsp), %xmm6
	addsd %xmm6, %xmm7                 # Lm
	# monotonicity test: keep Rm and Lm only when (Rm - s2)*(s2 - Lm) > 0,
	# otherwise both become s2
	movapd %xmm5, %xmm8
	subsd %xmm2, %xmm8
	movapd %xmm2, %xmm9
	subsd %xmm7, %xmm9
	mulsd %xmm9, %xmm8
	xorpd %xmm10, %xmm10
	ucomisd %xmm10, %xmm8
	ja 3f
	movapd %xmm2, %xmm5
	movapd %xmm2, %xmm7
3:
	# floors: density (v=0) and pressure (v=4)
	cmpq $0, %r11
	jne 1f
	maxsd SDEN(%rsp), %xmm5
	maxsd SDEN(%rsp), %xmm7
1:
	cmpq $32, %r11
	jne 2f
	maxsd SPRS(%rsp), %xmm5
	maxsd SPRS(%rsp), %xmm7
2:
	# store: k=0 -> QL (right face of cell f-1), k=1 -> QR (left face of cell f)
	cmpq $0, KOFS(%rsp)
	jne 4f
	movsd %xmm5, (%rsp,%r11,1)
	jmp 5f
4:
	movsd %xmm7, 56(%rsp,%r11,1)
5:
	addq $8, %r11
	cmpq $56, %r11
	jne .Lvloop

	incq KOFS(%rsp)
	cmpq $2, KOFS(%rsp)
	jne .Lkloop

	# ---- step 3: Riemann solver ----
	# flux is zero if min(rho_L, rho_R, p_L, p_R) < tiny
	movsd QL+0(%rsp), %xmm0
	minsd QR+0(%rsp), %xmm0
	minsd QL+32(%rsp), %xmm0
	minsd QR+32(%rsp), %xmm0
	ucomisd TINY(%rsp), %xmm0
	jb .Lzero

	PREP 0, CLs, ELs, ULs, FLs
	PREP 56, CRs, ERs, URs, FRs

	# SL = min(uL - cL, uR - cR), SR = max(uL + cL, uR + cR)
	movsd 8(%rsp), %xmm0
	subsd CLs(%rsp), %xmm0
	movsd 64(%rsp), %xmm1
	subsd CRs(%rsp), %xmm1
	minsd %xmm1, %xmm0
	movsd %xmm0, SLs(%rsp)
	movsd 8(%rsp), %xmm0
	addsd CLs(%rsp), %xmm0
	movsd 64(%rsp), %xmm1
	addsd CRs(%rsp), %xmm1
	maxsd %xmm1, %xmm0
	movsd %xmm0, SRs(%rsp)

	testq %rbp, %rbp
	jz .Lnormal
	movq (%r12,%r15,8), %rax           # shock flag of cell f-1
	orq 8(%r12,%r15,8), %rax           # | shock flag of cell f
	jz .Lnormal

	# ---- hybrid: HLL in shocked faces ----
	xorpd %xmm1, %xmm1
	movsd SLs(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	ja .Lcopy_FL                       # SL > 0
	movsd SRs(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jb .Lcopy_FR                       # SR < 0
	movsd SRs(%rsp), %xmm0
	mulsd SLs(%rsp), %xmm0
	movsd %xmm0, MS0(%rsp)             # SR*SL
	movsd SRs(%rsp), %xmm0
	subsd SLs(%rsp), %xmm0
	movsd %xmm0, MS1(%rsp)             # SR-SL
	HLLI 0
	HLLI 8
	HLLI 16
	HLLI 24
	HLLI 32
	jmp .Lflux_done

	# ---- default: HLLC ----
.Lnormal:
	xorpd %xmm1, %xmm1
	movsd SLs(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jae .Lcopy_FL                      # SL >= 0
	movsd SRs(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jb .Lcopy_FR                       # SR < 0

	# mL = rhoL (SL-uL), mR = rhoR (SR-uR)
	movsd SLs(%rsp), %xmm0
	subsd 8(%rsp), %xmm0
	mulsd 0(%rsp), %xmm0
	movsd %xmm0, MS2(%rsp)
	movsd SRs(%rsp), %xmm0
	subsd 64(%rsp), %xmm0
	mulsd 56(%rsp), %xmm0
	movsd %xmm0, MS3(%rsp)
	# qs = (mR uR - mL uL + pL - pR)/(mR - mL)
	movsd MS3(%rsp), %xmm0
	mulsd 64(%rsp), %xmm0
	movsd MS2(%rsp), %xmm1
	mulsd 8(%rsp), %xmm1
	subsd %xmm1, %xmm0
	addsd 32(%rsp), %xmm0
	subsd 88(%rsp), %xmm0
	movsd MS3(%rsp), %xmm1
	subsd MS2(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, MS4(%rsp)             # qs
	# ps = mL (qs - uL) + pL
	subsd 8(%rsp), %xmm0
	mulsd MS2(%rsp), %xmm0
	addsd 32(%rsp), %xmm0
	movsd %xmm0, MS5(%rsp)             # ps

	xorpd %xmm1, %xmm1
	movsd MS4(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jb .Lright_side                    # qs < 0 -> right side
	HLLCSIDE 0, SLs, ULs, FLs, ELs
	jmp .Lflux_done
.Lright_side:
	HLLCSIDE 56, SRs, URs, FRs, ERs
	jmp .Lflux_done

.Lcopy_FL:
	COPY5 FLs
	jmp .Lflux_done
.Lcopy_FR:
	COPY5 FRs
	jmp .Lflux_done
.Lzero:
	xorpd %xmm0, %xmm0
	movsd %xmm0, RES+0(%rsp)
	movsd %xmm0, RES+8(%rsp)
	movsd %xmm0, RES+16(%rsp)
	movsd %xmm0, RES+24(%rsp)
	movsd %xmm0, RES+32(%rsp)

.Lflux_done:
	# ---- step 4: viscosity (every face) ----
	movsd CVIS(%rsp), %xmm0
	xorpd %xmm1, %xmm1
	ucomisd %xmm1, %xmm0
	je .Lstore                         # cvisc == 0
	leaq 2(%r15), %rax                 # cell f-1 index + 3
	imulq $56, %rax, %rax              # byte offset of A = cell f-1
	CONS 0, VA                         # conserved vector of A
	CONS 56, VB                        # conserved vector of B = cell f
	movsd 8(%rbx,%rax,1), %xmm0        # u_A
	subsd 64(%rbx,%rax,1), %xmm0       # - u_B
	maxsd %xmm1, %xmm0
	mulsd CVIS(%rsp), %xmm0            # nu
	VISI 0
	VISI 8
	VISI 16
	VISI 24
	VISI 32

.Lstore:
	movsd RES+0(%rsp), %xmm0
	movsd %xmm0, 0(%r13)
	movsd RES+8(%rsp), %xmm0
	movsd %xmm0, 8(%r13)
	movsd RES+16(%rsp), %xmm0
	movsd %xmm0, 16(%r13)
	movsd RES+24(%rsp), %xmm0
	movsd %xmm0, 24(%r13)
	movsd RES+32(%rsp), %xmm0
	movsd %xmm0, 32(%r13)

	addq $40, %r13
	incq %r15
	cmpq %r14, %r15
	jle .Lface

	addq $FRAME, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret
	.size ni_faceflux, .-ni_faceflux

# ---------------- constants ----------------
	.section .rodata
	.p2align 4
ABSM:	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
K1:	.double 1.0
K05:	.double 0.5
K1E36:	.double 1e-36
K1EM99:	.double 1e-99
K085:	.double 0.85
K010:	.double 0.10
K075:	.double 0.75
K1312:	.double 1.0833333333333333
K025:	.double 0.25
K01:	.double 0.1
K03:	.double 0.3
K06:	.double 0.6
K5:	.double 5.0
K7:	.double 7.0
K11:	.double 11.0
K6:	.double 6.0

	.section .note.GNU-stack,"",@progbits
