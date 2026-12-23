# ni_faceflux - x86-64 System V, GNU as (AT&T), SSE2 scalar code only.
# Stack frame: fixed scratch area + dynamically sized Q+/Q- arrays.

	.text
	.globl ni_faceflux
	.type ni_faceflux, @function

# ---------------- frame layout (offsets from rsp) ----------------
	.equ TINY,    0
	.equ SDENS,   8
	.equ SPRES,  16
	.equ CVISCS, 24
	.equ HYBS,   32
	.equ QPBASE, 48
	.equ QMBASE, 56
	.equ QPJ,    64
	.equ QMJ,    72
	.equ B1S,    96
	.equ B2S,   104
	.equ B3S,   112
	.equ TAUS,  120
	.equ S1S,   128
	.equ S2S,   136
	.equ S3S,   144
	.equ W1P,   152
	.equ W2P,   160
	.equ W3P,   168
	.equ W1M,   176
	.equ W2M,   184
	.equ W3M,   192
	.equ FVS,   200
	.equ ONEFS, 208
	.equ HFS,   376
	.equ RL,    256
	.equ UL,    264
	.equ VL,    272
	.equ WL,    280
	.equ PL,    288
	.equ GL,    296
	.equ EL,    304
	.equ RR,    312
	.equ UR,    320
	.equ VR,    328
	.equ WR,    336
	.equ PR,    344
	.equ GR,    352
	.equ ER,    360
	.equ CL,    384
	.equ CR,    392
	.equ SL,    400
	.equ SR,    408
	.equ QS,    416
	.equ PS,    424
	.equ NL,    432
	.equ NR,    440
	.equ DL,    448
	.equ DR,    456
	.equ ETL,   464
	.equ ETR,   472
	.equ FLA,   480
	.equ FRA,   520
	.equ ULA,   560
	.equ URA,   600
	.equ USL,   640
	.equ USR,   680
	.equ FRV,   720
	.equ NUS,   760
	.equ FIXED, 800

# ---------------- macros ----------------
# Compute sound speed, total energy, F_s and U_s for one side.
	.macro SIDESTATE mr, mu, mv, mw, mp, mg, me, mcs, met, mfd, mud
	movsd \mg(%rsp), %xmm0
	mulsd \mp(%rsp), %xmm0
	divsd \mr(%rsp), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, \mcs(%rsp)
	movsd \mu(%rsp), %xmm0
	mulsd %xmm0, %xmm0
	movsd \mv(%rsp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd \mw(%rsp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd \mr(%rsp), %xmm1
	mulsd .Lkhalf(%rip), %xmm1
	mulsd %xmm0, %xmm1
	addsd \me(%rsp), %xmm1
	movsd %xmm1, \met(%rsp)
	movsd \mr(%rsp), %xmm0
	movsd \mu(%rsp), %xmm1
	movapd %xmm0, %xmm2
	mulsd %xmm1, %xmm2
	movsd %xmm2, \mfd+0(%rsp)
	movapd %xmm2, %xmm3
	mulsd %xmm1, %xmm3
	addsd \mp(%rsp), %xmm3
	movsd %xmm3, \mfd+8(%rsp)
	movapd %xmm2, %xmm3
	mulsd \mv(%rsp), %xmm3
	movsd %xmm3, \mfd+16(%rsp)
	movapd %xmm2, %xmm3
	mulsd \mw(%rsp), %xmm3
	movsd %xmm3, \mfd+24(%rsp)
	movsd \met(%rsp), %xmm3
	addsd \mp(%rsp), %xmm3
	mulsd %xmm1, %xmm3
	movsd %xmm3, \mfd+32(%rsp)
	movsd %xmm0, \mud+0(%rsp)
	movsd %xmm2, \mud+8(%rsp)
	movapd %xmm0, %xmm3
	mulsd \mv(%rsp), %xmm3
	movsd %xmm3, \mud+16(%rsp)
	movapd %xmm0, %xmm3
	mulsd \mw(%rsp), %xmm3
	movsd %xmm3, \mud+24(%rsp)
	movsd \met(%rsp), %xmm3
	movsd %xmm3, \mud+32(%rsp)
	.endm

# U*_s = (rho N/D, (rho N/D) q*, rho v N/D, rho w N/D, (E N + p* q* - p u)/D)
	.macro USTAR mr, mv, mw, mp, met, mu, mn, md, mdst
	movsd \mr(%rsp), %xmm2
	mulsd \mn(%rsp), %xmm2
	movsd \md(%rsp), %xmm3
	movapd %xmm2, %xmm4
	divsd %xmm3, %xmm4
	movsd %xmm4, \mdst+0(%rsp)
	movapd %xmm4, %xmm5
	mulsd QS(%rsp), %xmm5
	movsd %xmm5, \mdst+8(%rsp)
	movsd \mr(%rsp), %xmm6
	mulsd \mv(%rsp), %xmm6
	mulsd \mn(%rsp), %xmm6
	divsd %xmm3, %xmm6
	movsd %xmm6, \mdst+16(%rsp)
	movsd \mr(%rsp), %xmm6
	mulsd \mw(%rsp), %xmm6
	mulsd \mn(%rsp), %xmm6
	divsd %xmm3, %xmm6
	movsd %xmm6, \mdst+24(%rsp)
	movsd \met(%rsp), %xmm7
	mulsd \mn(%rsp), %xmm7
	movsd PS(%rsp), %xmm8
	mulsd QS(%rsp), %xmm8
	addsd %xmm8, %xmm7
	movsd \mp(%rsp), %xmm8
	mulsd \mu(%rsp), %xmm8
	subsd %xmm8, %xmm7
	divsd %xmm3, %xmm7
	movsd %xmm7, \mdst+32(%rsp)
	.endm

# ---------------- code ----------------
ni_faceflux:
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15
	mov %rsp, %rbp
	mov %rdi, %r12                 # n
	mov %rsi, %r13                 # q
	mov %rdx, %r14                 # shock
	mov %r8,  %r15                 # flux

	lea 2(%rdi), %rax              # n+2 cells
	imul $112, %rax, %rax          # Q+ and Q- arrays: 2*7*8 bytes per cell
	add $(FIXED+16), %rax
	sub %rax, %rsp
	and $-16, %rsp

	mov %rcx, HYBS(%rsp)
	movsd %xmm0, TINY(%rsp)
	movsd %xmm1, SDENS(%rsp)
	movsd %xmm2, SPRES(%rsp)
	movsd %xmm3, CVISCS(%rsp)

	lea FIXED(%rsp), %rax
	mov %rax, QPBASE(%rsp)
	lea 2(%r12), %rcx
	imul $56, %rcx, %rcx
	add %rax, %rcx
	mov %rcx, QMBASE(%rsp)

# ===== pass 1: for cells C = -1..n (j = C+1 = 0..n+1) =====
	xor %ebx, %ebx
.Lp1_cell:
	imul $56, %rbx, %rax
	mov QPBASE(%rsp), %rcx
	add %rax, %rcx
	mov %rcx, QPJ(%rsp)
	mov QMBASE(%rsp), %rcx
	add %rax, %rcx
	mov %rcx, QMJ(%rsp)
	lea 112(%r13,%rax), %r9        # r9 = &q[cell C]

	# ---- flattening f_C ----
	movsd 88(%r9), %xmm0           # p_{C+1}
	subsd -24(%r9), %xmm0          # - p_{C-1}
	andpd .Labsmask(%rip), %xmm0   # dp
	movsd 144(%r9), %xmm1          # p_{C+2}
	subsd -80(%r9), %xmm1          # - p_{C-2}
	andpd .Labsmask(%rip), %xmm1
	maxsd .Lk1e99(%rip), %xmm1     # den
	movapd %xmm0, %xmm2            # dp
	divsd %xmm1, %xmm0             # b
	movsd 40(%r9), %xmm3           # gamma_C
	mulsd 32(%r9), %xmm3           # gamma_C * p_C
	divsd %xmm3, %xmm2             # Z
	movsd .Lk085(%rip), %xmm4
	subsd %xmm0, %xmm4             # 0.85 - b
	divsd .Lkden(%rip), %xmm4
	minsd .Lk1(%rip), %xmm4
	maxsd .Lk0(%rip), %xmm4        # a
	movsd .Lk075(%rip), %xmm5
	subsd %xmm2, %xmm5             # 0.75 - Z
	divsd .Lkhalf(%rip), %xmm5
	minsd .Lk1(%rip), %xmm5        # g
	maxsd %xmm5, %xmm4             # max(a, g)
	movsd .Lk1(%rip), %xmm7        # default f = 1
	movsd 8(%r9), %xmm6            # u_C
	ucomisd 64(%r9), %xmm6         # u_C vs u_{C+1}
	jbe .Lfdone                    # not (u_{C+1} < u_C)
	movapd %xmm4, %xmm7
.Lfdone:
	movsd %xmm7, FVS(%rsp)
	movsd .Lk1(%rip), %xmm8
	subsd %xmm7, %xmm8
	movsd %xmm8, ONEFS(%rsp)

	# ---- reconstruction for each of the 7 variables ----
	xor %r10, %r10
.Lp1_var:
	movsd -112(%r9,%r10), %xmm8    # a = q_{-2}
	movsd -56(%r9,%r10), %xmm9     # b = q_{-1}
	movsd (%r9,%r10), %xmm10       # c = q_0
	movsd 56(%r9,%r10), %xmm11     # d = q_1
	movsd 112(%r9,%r10), %xmm12    # e = q_2

	# beta1
	movapd %xmm9, %xmm0
	addsd %xmm9, %xmm0             # 2b
	movapd %xmm8, %xmm1
	subsd %xmm0, %xmm1             # a - 2b
	addsd %xmm10, %xmm1            # t1
	movapd %xmm1, %xmm0
	mulsd %xmm1, %xmm0
	mulsd .Lk1312(%rip), %xmm0
	movapd %xmm9, %xmm2
	addsd %xmm9, %xmm2             # 2b
	addsd %xmm2, %xmm2             # 4b
	movapd %xmm8, %xmm3
	subsd %xmm2, %xmm3             # a - 4b
	movapd %xmm10, %xmm4
	mulsd .Lk3(%rip), %xmm4        # 3c
	addsd %xmm4, %xmm3             # t2
	mulsd %xmm3, %xmm3
	mulsd .Lk025(%rip), %xmm3
	addsd %xmm3, %xmm0
	movsd %xmm0, B1S(%rsp)

	# beta2
	movapd %xmm10, %xmm1
	addsd %xmm10, %xmm1            # 2c
	movapd %xmm9, %xmm2
	subsd %xmm1, %xmm2             # b - 2c
	addsd %xmm11, %xmm2            # t3
	movapd %xmm2, %xmm0
	mulsd %xmm2, %xmm0
	mulsd .Lk1312(%rip), %xmm0
	movapd %xmm9, %xmm3
	subsd %xmm11, %xmm3            # t4 = b - d
	mulsd %xmm3, %xmm3
	mulsd .Lk025(%rip), %xmm3
	addsd %xmm3, %xmm0
	movsd %xmm0, B2S(%rsp)

	# beta3
	movapd %xmm11, %xmm1
	addsd %xmm11, %xmm1            # 2d
	movapd %xmm10, %xmm2
	subsd %xmm1, %xmm2             # c - 2d
	addsd %xmm12, %xmm2            # t5
	movapd %xmm2, %xmm0
	mulsd %xmm2, %xmm0
	mulsd .Lk1312(%rip), %xmm0
	movapd %xmm10, %xmm3
	mulsd .Lk3(%rip), %xmm3        # 3c
	movapd %xmm11, %xmm4
	addsd %xmm11, %xmm4            # 2d
	addsd %xmm4, %xmm4             # 4d
	subsd %xmm4, %xmm3             # 3c - 4d
	addsd %xmm12, %xmm3            # t6
	mulsd %xmm3, %xmm3
	mulsd .Lk025(%rip), %xmm3
	addsd %xmm3, %xmm0
	movsd %xmm0, B3S(%rsp)

	# tau5 = |beta1 - beta3|
	movsd B1S(%rsp), %xmm0
	subsd B3S(%rsp), %xmm0
	andpd .Labsmask(%rip), %xmm0
	movsd %xmm0, TAUS(%rsp)

	# s_k = 1 + tau5 / (beta_k + 1e-36)
	movsd TAUS(%rsp), %xmm5
	movsd B1S(%rsp), %xmm1
	addsd .Lk1e36(%rip), %xmm1
	movapd %xmm5, %xmm0
	divsd %xmm1, %xmm0
	addsd .Lk1(%rip), %xmm0
	movsd %xmm0, S1S(%rsp)
	movsd B2S(%rsp), %xmm1
	addsd .Lk1e36(%rip), %xmm1
	movapd %xmm5, %xmm0
	divsd %xmm1, %xmm0
	addsd .Lk1(%rip), %xmm0
	movsd %xmm0, S2S(%rsp)
	movsd B3S(%rsp), %xmm1
	addsd .Lk1e36(%rip), %xmm1
	movapd %xmm5, %xmm0
	divsd %xmm1, %xmm0
	addsd .Lk1(%rip), %xmm0
	movsd %xmm0, S3S(%rsp)

	# plus weights: alpha = (0.1, 0.6, 0.3) * s
	movsd S1S(%rsp), %xmm0
	mulsd .Lk01(%rip), %xmm0
	movsd S2S(%rsp), %xmm1
	mulsd .Lk06(%rip), %xmm1
	movsd S3S(%rsp), %xmm2
	mulsd .Lk03(%rip), %xmm2
	movapd %xmm0, %xmm3
	addsd %xmm1, %xmm3
	addsd %xmm2, %xmm3
	divsd %xmm3, %xmm0
	divsd %xmm3, %xmm1
	divsd %xmm3, %xmm2
	movsd %xmm0, W1P(%rsp)
	movsd %xmm1, W2P(%rsp)
	movsd %xmm2, W3P(%rsp)

	# minus weights: alpha = (0.3, 0.6, 0.1) * s
	movsd S1S(%rsp), %xmm4
	mulsd .Lk03(%rip), %xmm4
	movsd S2S(%rsp), %xmm5
	mulsd .Lk06(%rip), %xmm5
	movsd S3S(%rsp), %xmm6
	mulsd .Lk01(%rip), %xmm6
	movapd %xmm4, %xmm7
	addsd %xmm5, %xmm7
	addsd %xmm6, %xmm7
	divsd %xmm7, %xmm4
	divsd %xmm7, %xmm5
	divsd %xmm7, %xmm6
	movsd %xmm4, W1M(%rsp)
	movsd %xmm5, W2M(%rsp)
	movsd %xmm6, W3M(%rsp)

	# P1 -> xmm0, P2 -> xmm1, P3 -> xmm2
	movapd %xmm8, %xmm0
	mulsd .Lk13(%rip), %xmm0
	movapd %xmm9, %xmm1
	mulsd .Lk76(%rip), %xmm1
	subsd %xmm1, %xmm0
	movapd %xmm10, %xmm1
	mulsd .Lk116(%rip), %xmm1
	addsd %xmm1, %xmm0                 # P1

	movapd %xmm10, %xmm1
	mulsd .Lk56(%rip), %xmm1
	movapd %xmm9, %xmm2
	mulsd .Lk16(%rip), %xmm2
	subsd %xmm2, %xmm1
	movapd %xmm11, %xmm2
	mulsd .Lk13(%rip), %xmm2
	addsd %xmm2, %xmm1                 # P2

	movapd %xmm10, %xmm2
	mulsd .Lk13(%rip), %xmm2
	movapd %xmm11, %xmm3
	mulsd .Lk56(%rip), %xmm3
	addsd %xmm3, %xmm2
	movapd %xmm12, %xmm3
	mulsd .Lk16(%rip), %xmm3
	subsd %xmm3, %xmm2                 # P3

	# M1 -> xmm3, M2 -> xmm4, M3 -> xmm5
	movapd %xmm9, %xmm3
	mulsd .Lk56(%rip), %xmm3
	movapd %xmm8, %xmm4
	mulsd .Lk16(%rip), %xmm4
	subsd %xmm4, %xmm3
	movapd %xmm10, %xmm4
	mulsd .Lk13(%rip), %xmm4
	addsd %xmm4, %xmm3                 # M1

	movapd %xmm9, %xmm4
	mulsd .Lk13(%rip), %xmm4
	movapd %xmm10, %xmm5
	mulsd .Lk56(%rip), %xmm5
	addsd %xmm5, %xmm4
	movapd %xmm11, %xmm5
	mulsd .Lk16(%rip), %xmm5
	subsd %xmm5, %xmm4                 # M2

	movapd %xmm10, %xmm5
	mulsd .Lk116(%rip), %xmm5
	movapd %xmm11, %xmm6
	mulsd .Lk76(%rip), %xmm6
	subsd %xmm6, %xmm5
	movapd %xmm12, %xmm6
	mulsd .Lk13(%rip), %xmm6
	addsd %xmm6, %xmm5                 # M3

	# q+ = f * sum w+ P + (1-f) c
	movsd W1P(%rsp), %xmm6
	mulsd %xmm0, %xmm6
	movsd W2P(%rsp), %xmm7
	mulsd %xmm1, %xmm7
	addsd %xmm7, %xmm6
	movsd W3P(%rsp), %xmm7
	mulsd %xmm2, %xmm7
	addsd %xmm7, %xmm6
	mulsd FVS(%rsp), %xmm6
	movsd ONEFS(%rsp), %xmm7
	mulsd %xmm10, %xmm7
	addsd %xmm7, %xmm6                 # q+

	# q- = f * sum w- M + (1-f) c
	movsd W1M(%rsp), %xmm0
	mulsd %xmm3, %xmm0
	movsd W2M(%rsp), %xmm7
	mulsd %xmm4, %xmm7
	addsd %xmm7, %xmm0
	movsd W3M(%rsp), %xmm7
	mulsd %xmm5, %xmm7
	addsd %xmm7, %xmm0
	mulsd FVS(%rsp), %xmm0
	movsd ONEFS(%rsp), %xmm7
	mulsd %xmm10, %xmm7
	addsd %xmm7, %xmm0                 # q-

	# condition (q+ - c)(c - q-) <= 0 gives both = c
	movapd %xmm6, %xmm1
	subsd %xmm10, %xmm1
	movapd %xmm10, %xmm2
	subsd %xmm0, %xmm2
	mulsd %xmm2, %xmm1
	xorpd %xmm3, %xmm3
	ucomisd %xmm3, %xmm1
	ja .Lkeep1
	movapd %xmm10, %xmm6
	movapd %xmm10, %xmm0
.Lkeep1:
	mov QPJ(%rsp), %rax
	movsd %xmm6, (%rax,%r10)
	mov QMJ(%rsp), %rax
	movsd %xmm0, (%rax,%r10)

	add $8, %r10
	cmp $56, %r10
	jb .Lp1_var

	inc %rbx
	lea 2(%r12), %rax
	cmp %rax, %rbx
	jb .Lp1_cell

# ===== pass 2: faces f = 0..n =====
	xor %ebx, %ebx
.Lp2_face:
	imul $56, %rbx, %rax
	mov QPBASE(%rsp), %rcx
	add %rax, %rcx                 # Q+ of cell f-1 (j = f)
	mov QMBASE(%rsp), %rdx
	add %rax, %rdx
	add $56, %rdx                  # Q- of cell f   (j = f+1)
	xor %r10, %r10
.Lcopy:
	movsd (%rcx,%r10), %xmm0
	movsd %xmm0, RL(%rsp,%r10)
	movsd (%rdx,%r10), %xmm0
	movsd %xmm0, RR(%rsp,%r10)
	add $8, %r10
	cmp $56, %r10
	jb .Lcopy

	# clamp densities and pressures
	movsd RL(%rsp), %xmm0
	maxsd SDENS(%rsp), %xmm0
	movsd %xmm0, RL(%rsp)
	movsd PL(%rsp), %xmm0
	maxsd SPRES(%rsp), %xmm0
	movsd %xmm0, PL(%rsp)
	movsd RR(%rsp), %xmm0
	maxsd SDENS(%rsp), %xmm0
	movsd %xmm0, RR(%rsp)
	movsd PR(%rsp), %xmm0
	maxsd SPRES(%rsp), %xmm0
	movsd %xmm0, PR(%rsp)

	# H = shock[f] != 0 || shock[f+1] != 0
	mov (%r14,%rbx,8), %rax
	or 8(%r14,%rbx,8), %rax
	setne %al
	movzbq %al, %rax
	mov %rax, HFS(%rsp)

	# zero test
	xorpd %xmm1, %xmm1
	movsd RL(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jbe .Lz1
	ucomisd TINY(%rsp), %xmm0
	jb .Lzero
.Lz1:
	movsd PL(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jbe .Lz2
	ucomisd TINY(%rsp), %xmm0
	jb .Lzero
.Lz2:
	movsd RR(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jbe .Lz3
	ucomisd TINY(%rsp), %xmm0
	jb .Lzero
.Lz3:
	movsd PR(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jbe .Lz4
	ucomisd TINY(%rsp), %xmm0
	jb .Lzero
.Lz4:
	jmp .Lnonzero

.Lzero:
	xorpd %xmm0, %xmm0
	movsd %xmm0, FRV(%rsp)
	movsd %xmm0, FRV+8(%rsp)
	movsd %xmm0, FRV+16(%rsp)
	movsd %xmm0, FRV+24(%rsp)
	movsd %xmm0, FRV+32(%rsp)
	jmp .Lvisc

.Lnonzero:
	SIDESTATE RL, UL, VL, WL, PL, GL, EL, CL, ETL, FLA, ULA
	SIDESTATE RR, UR, VR, WR, PR, GR, ER, CR, ETR, FRA, URA

	# S_L = min(uL - cL, uR - cR), S_R = max(uL + cL, uR + cR)
	movsd UL(%rsp), %xmm0
	subsd CL(%rsp), %xmm0
	movsd UR(%rsp), %xmm1
	subsd CR(%rsp), %xmm1
	minsd %xmm1, %xmm0
	movsd %xmm0, SL(%rsp)
	movsd UL(%rsp), %xmm0
	addsd CL(%rsp), %xmm0
	movsd UR(%rsp), %xmm1
	addsd CR(%rsp), %xmm1
	maxsd %xmm1, %xmm0
	movsd %xmm0, SR(%rsp)

	# N_L = S_L - uL, N_R = S_R - uR
	movsd SL(%rsp), %xmm0
	subsd UL(%rsp), %xmm0
	movsd %xmm0, NL(%rsp)
	movsd SR(%rsp), %xmm0
	subsd UR(%rsp), %xmm0
	movsd %xmm0, NR(%rsp)

	# q*
	movsd RR(%rsp), %xmm0
	mulsd UR(%rsp), %xmm0
	mulsd NR(%rsp), %xmm0
	movsd RL(%rsp), %xmm1
	mulsd UL(%rsp), %xmm1
	mulsd NL(%rsp), %xmm1
	subsd %xmm1, %xmm0
	addsd PL(%rsp), %xmm0
	subsd PR(%rsp), %xmm0
	movsd RR(%rsp), %xmm2
	mulsd NR(%rsp), %xmm2
	movsd RL(%rsp), %xmm3
	mulsd NL(%rsp), %xmm3
	subsd %xmm3, %xmm2
	divsd %xmm2, %xmm0
	movsd %xmm0, QS(%rsp)

	# p* = rhoL NL (q* - uL) + pL
	movsd RL(%rsp), %xmm0
	mulsd NL(%rsp), %xmm0
	movsd QS(%rsp), %xmm1
	subsd UL(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	addsd PL(%rsp), %xmm0
	movsd %xmm0, PS(%rsp)

	# D_L = S_L - q*, D_R = S_R - q*
	movsd SL(%rsp), %xmm0
	subsd QS(%rsp), %xmm0
	movsd %xmm0, DL(%rsp)
	movsd SR(%rsp), %xmm0
	subsd QS(%rsp), %xmm0
	movsd %xmm0, DR(%rsp)

	USTAR RL, VL, WL, PL, ETL, UL, NL, DL, USL
	USTAR RR, VR, WR, PR, ETR, UR, NR, DR, USR

	# hybrid (HLL) branch if hybrid != 0 and H
	cmpq $0, HYBS(%rsp)
	je .Lnormal
	cmpq $0, HFS(%rsp)
	je .Lnormal
	xorpd %xmm1, %xmm1
	movsd SL(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	ja .Lhyb1                      # S_L > 0 -> F_L
	movsd SR(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jb .Lhyb2                      # S_R < 0 -> F_R
	xor %r10, %r10
.Lhyb3:
	movsd SR(%rsp), %xmm0
	mulsd FLA(%rsp,%r10), %xmm0    # S_R F_L
	movsd SL(%rsp), %xmm1
	mulsd FRA(%rsp,%r10), %xmm1    # S_L F_R
	subsd %xmm1, %xmm0
	movsd SR(%rsp), %xmm2
	mulsd SL(%rsp), %xmm2          # S_R S_L
	movsd URA(%rsp,%r10), %xmm3
	subsd ULA(%rsp,%r10), %xmm3    # U_R - U_L
	mulsd %xmm3, %xmm2
	addsd %xmm2, %xmm0
	movsd SR(%rsp), %xmm4
	subsd SL(%rsp), %xmm4          # S_R - S_L
	divsd %xmm4, %xmm0
	movsd %xmm0, FRV(%rsp,%r10)
	add $8, %r10
	cmp $40, %r10
	jb .Lhyb3
	jmp .Lvisc

.Lhyb1:
	xor %r10, %r10
.Lhyb1l:
	movsd FLA(%rsp,%r10), %xmm0
	movsd %xmm0, FRV(%rsp,%r10)
	add $8, %r10
	cmp $40, %r10
	jb .Lhyb1l
	jmp .Lvisc

.Lhyb2:
	xor %r10, %r10
.Lhyb2l:
	movsd FRA(%rsp,%r10), %xmm0
	movsd %xmm0, FRV(%rsp,%r10)
	add $8, %r10
	cmp $40, %r10
	jb .Lhyb2l
	jmp .Lvisc

# standard HLLC-type selection
.Lnormal:
	xorpd %xmm1, %xmm1
	movsd SL(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jae .Lcase1                    # S_L >= 0
	movsd QS(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jae .Lcase2                    # S_L < 0, q* >= 0
	movsd SR(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jae .Lcase3                    # S_L < 0, q* < 0, S_R >= 0
	jmp .Lcase4

.Lcase1:                           # F_L
	xor %r10, %r10
.Lc1l:
	movsd FLA(%rsp,%r10), %xmm0
	movsd %xmm0, FRV(%rsp,%r10)
	add $8, %r10
	cmp $40, %r10
	jb .Lc1l
	jmp .Lvisc

.Lcase2:                           # F_L + S_L (U*_L - U_L)
	xor %r10, %r10
.Lc2l:
	movsd USL(%rsp,%r10), %xmm0
	subsd ULA(%rsp,%r10), %xmm0
	mulsd SL(%rsp), %xmm0
	addsd FLA(%rsp,%r10), %xmm0
	movsd %xmm0, FRV(%rsp,%r10)
	add $8, %r10
	cmp $40, %r10
	jb .Lc2l
	jmp .Lvisc

.Lcase3:                           # F_R + S_R (U*_R - U_R)
	xor %r10, %r10
.Lc3l:
	movsd USR(%rsp,%r10), %xmm0
	subsd URA(%rsp,%r10), %xmm0
	mulsd SR(%rsp), %xmm0
	addsd FRA(%rsp,%r10), %xmm0
	movsd %xmm0, FRV(%rsp,%r10)
	add $8, %r10
	cmp $40, %r10
	jb .Lc3l
	jmp .Lvisc

.Lcase4:                           # F_R
	xor %r10, %r10
.Lc4l:
	movsd FRA(%rsp,%r10), %xmm0
	movsd %xmm0, FRV(%rsp,%r10)
	add $8, %r10
	cmp $40, %r10
	jb .Lc4l
	jmp .Lvisc

# ---- artificial viscosity and output ----
# F^v = F^R + nu (W_A - W_B), W = (rho, rho u, rho v, rho w, E^v)
.Lvisc:
	mov %rbx, %rax
	imul $56, %rax, %rax
	lea 112(%r13,%rax), %rsi       # cell A = f-1
	lea 168(%r13,%rax), %rdi       # cell B = f

	# nu = C_v * max(u_A - u_B, 0) -> xmm7
	movsd 8(%rsi), %xmm7
	subsd 8(%rdi), %xmm7
	xorpd %xmm1, %xmm1
	maxsd %xmm1, %xmm7
	mulsd CVISCS(%rsp), %xmm7

	# d0 = rho_A - rho_B -> xmm0
	movsd (%rsi), %xmm0
	subsd (%rdi), %xmm0
	# d1 = rho_A u_A - rho_B u_B -> xmm1
	movsd (%rsi), %xmm1
	mulsd 8(%rsi), %xmm1
	movsd (%rdi), %xmm8
	mulsd 8(%rdi), %xmm8
	subsd %xmm8, %xmm1
	# d2 = rho_A v_A - rho_B v_B -> xmm2
	movsd (%rsi), %xmm2
	mulsd 16(%rsi), %xmm2
	movsd (%rdi), %xmm8
	mulsd 16(%rdi), %xmm8
	subsd %xmm8, %xmm2
	# d3 = rho_A w_A - rho_B w_B -> xmm3
	movsd (%rsi), %xmm3
	mulsd 24(%rsi), %xmm3
	movsd (%rdi), %xmm8
	mulsd 24(%rdi), %xmm8
	subsd %xmm8, %xmm3

	# E^v_A -> xmm5
	movsd 8(%rsi), %xmm4
	mulsd %xmm4, %xmm4
	movsd 16(%rsi), %xmm5
	mulsd %xmm5, %xmm5
	addsd %xmm5, %xmm4
	movsd 24(%rsi), %xmm5
	mulsd %xmm5, %xmm5
	addsd %xmm5, %xmm4
	movsd (%rsi), %xmm5
	mulsd .Lkhalf(%rip), %xmm5
	mulsd %xmm4, %xmm5
	addsd 48(%rsi), %xmm5

	# E^v_B -> xmm4
	movsd 8(%rdi), %xmm6
	mulsd %xmm6, %xmm6
	movsd 16(%rdi), %xmm4
	mulsd %xmm4, %xmm4
	addsd %xmm4, %xmm6
	movsd 24(%rdi), %xmm4
	mulsd %xmm4, %xmm4
	addsd %xmm4, %xmm6
	movsd (%rdi), %xmm4
	mulsd .Lkhalf(%rip), %xmm4
	mulsd %xmm6, %xmm4
	addsd 48(%rdi), %xmm4

	subsd %xmm4, %xmm5             # d4 = E^v_A - E^v_B -> xmm5

	# flux[5f + v] = F^R_v + nu * d_v
	lea (%rbx,%rbx,4), %rdx
	shl $3, %rdx                   # 40 f

	movapd %xmm7, %xmm8
	mulsd %xmm0, %xmm8
	addsd FRV(%rsp), %xmm8
	movsd %xmm8, (%r15,%rdx)

	movapd %xmm7, %xmm8
	mulsd %xmm1, %xmm8
	addsd FRV+8(%rsp), %xmm8
	movsd %xmm8, 8(%r15,%rdx)

	movapd %xmm7, %xmm8
	mulsd %xmm2, %xmm8
	addsd FRV+16(%rsp), %xmm8
	movsd %xmm8, 16(%r15,%rdx)

	movapd %xmm7, %xmm8
	mulsd %xmm3, %xmm8
	addsd FRV+24(%rsp), %xmm8
	movsd %xmm8, 24(%r15,%rdx)

	movapd %xmm7, %xmm8
	mulsd %xmm5, %xmm8
	addsd FRV+32(%rsp), %xmm8
	movsd %xmm8, 32(%r15,%rdx)

	inc %rbx
	cmp %r12, %rbx
	jle .Lp2_face

# ---- epilogue ----
	mov %rbp, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	pop %rbx
	ret

	.size ni_faceflux, .-ni_faceflux

# ---------------- constants ----------------
	.section .rodata
	.p2align 4
.Labsmask:
	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
	.p2align 3
.Lk0:    .double 0.0
.Lk1:    .double 1.0
.Lkhalf: .double 0.5
.Lk3:    .double 3.0
.Lk025:  .double 0.25
.Lk13:   .double 0.3333333333333333
.Lk16:   .double 0.16666666666666666
.Lk56:   .double 0.8333333333333334
.Lk76:   .double 1.1666666666666667
.Lk116:  .double 1.8333333333333333
.Lk1312: .double 1.0833333333333333
.Lk01:   .double 0.1
.Lk03:   .double 0.3
.Lk06:   .double 0.6
.Lk085:  .double 0.85
.Lk075:  .double 0.75
.Lkden:  .double 0.09999999999999997779553950749686919152736663818359375
.Lk1e99: .double 1e-99
.Lk1e36: .double 1e-36

	.section .note.GNU-stack,"",@progbits
