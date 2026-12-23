	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function

# Frame layout (offsets from %rsp, after the prologue):
#    0: tiny      8: smalldens    16: smallpres    24: cvisc
#   32: left[]  base (LB)        40: right[] base (RB)
#   64..319: 32 double scratch slots
#  320: flat[]  (n+2 doubles, flat[c+1] for cell c)
#  then left[]  (7*(n+2) doubles, index 7*(c+1)+k)
#  then right[] (7*(n+2) doubles, index 7*(c+1)+k)

# ---------------------------------------------------------------
# STATE base, uo, fo, co
#   From primitive state at \base compute U_K (5 values at \uo),
#   F_K (5 values at \fo) and sound speed c_K (at \co).
# ---------------------------------------------------------------
	.macro STATE base, uo, fo, co
	movsd	0(\base), %xmm0		# rho
	movsd	8(\base), %xmm1		# u
	movsd	16(\base), %xmm2	# v
	movsd	24(\base), %xmm3	# w
	movsd	32(\base), %xmm4	# p
	movsd	40(\base), %xmm5	# gamma
	movsd	48(\base), %xmm6	# re
	movapd	%xmm1, %xmm7
	mulsd	%xmm1, %xmm7
	movapd	%xmm2, %xmm8
	mulsd	%xmm2, %xmm8
	addsd	%xmm8, %xmm7
	movapd	%xmm3, %xmm8
	mulsd	%xmm3, %xmm8
	addsd	%xmm8, %xmm7
	mulsd	%xmm0, %xmm7
	mulsd	.LC_05(%rip), %xmm7
	addsd	%xmm6, %xmm7		# xmm7 = U4
	movsd	%xmm0, \uo(%rsp)	# U0 = rho
	movapd	%xmm0, %xmm9
	mulsd	%xmm1, %xmm9		# xmm9 = rho*u = U1
	movsd	%xmm9, \uo+8(%rsp)
	movapd	%xmm0, %xmm10
	mulsd	%xmm2, %xmm10		# xmm10 = rho*v = U2
	movsd	%xmm10, \uo+16(%rsp)
	movapd	%xmm0, %xmm11
	mulsd	%xmm3, %xmm11		# xmm11 = rho*w = U3
	movsd	%xmm11, \uo+24(%rsp)
	movsd	%xmm7, \uo+32(%rsp)	# U4
	# F0 = U0*u, F1 = U1*u + p, F2 = U2*u, F3 = U3*u, F4 = (U4 + p)*u
	movsd	%xmm9, \fo(%rsp)
	movapd	%xmm9, %xmm12
	mulsd	%xmm1, %xmm12
	addsd	%xmm4, %xmm12
	movsd	%xmm12, \fo+8(%rsp)
	movapd	%xmm10, %xmm12
	mulsd	%xmm1, %xmm12
	movsd	%xmm12, \fo+16(%rsp)
	movapd	%xmm11, %xmm12
	mulsd	%xmm1, %xmm12
	movsd	%xmm12, \fo+24(%rsp)
	movapd	%xmm7, %xmm12
	addsd	%xmm4, %xmm12
	mulsd	%xmm1, %xmm12
	movsd	%xmm12, \fo+32(%rsp)
	# c = sqrt(gamma*p/rho)
	movapd	%xmm5, %xmm12
	mulsd	%xmm4, %xmm12
	divsd	%xmm0, %xmm12
	sqrtsd	%xmm12, %xmm12
	movsd	%xmm12, \co(%rsp)
	.endm

# ---------------------------------------------------------------
# CVEC base, oo
#   Conservative vector C_X (5 values) of the raw cell at \base,
#   stored at \oo(%rsp).
# ---------------------------------------------------------------
	.macro CVEC base, oo
	movsd	0(\base), %xmm0		# rho
	movsd	8(\base), %xmm1		# u
	movsd	16(\base), %xmm2	# v
	movsd	24(\base), %xmm3	# w
	movsd	48(\base), %xmm6	# re
	movapd	%xmm1, %xmm7
	mulsd	%xmm1, %xmm7
	movapd	%xmm2, %xmm8
	mulsd	%xmm2, %xmm8
	addsd	%xmm8, %xmm7
	movapd	%xmm3, %xmm8
	mulsd	%xmm3, %xmm8
	addsd	%xmm8, %xmm7
	mulsd	%xmm0, %xmm7
	mulsd	.LC_05(%rip), %xmm7
	addsd	%xmm6, %xmm7		# E
	movsd	%xmm0, \oo(%rsp)
	movapd	%xmm0, %xmm9
	mulsd	%xmm1, %xmm9
	movsd	%xmm9, \oo+8(%rsp)
	movapd	%xmm0, %xmm9
	mulsd	%xmm2, %xmm9
	movsd	%xmm9, \oo+16(%rsp)
	movapd	%xmm0, %xmm9
	mulsd	%xmm3, %xmm9
	movsd	%xmm9, \oo+24(%rsp)
	movsd	%xmm7, \oo+32(%rsp)
	.endm

ni_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# q
	movq	%rdx, %r14		# shock
	movq	%rcx, %r15		# hybrid
	movq	%r8, %rbx		# flux

	# allocate workspace: 320 + 120*(n+2) bytes (plus slack)
	leaq	2(%r12), %rax
	imulq	$120, %rax, %rax
	addq	$336, %rax
	subq	%rax, %rsp
	andq	$-16, %rsp

	movsd	%xmm0, 0(%rsp)		# tiny
	movsd	%xmm1, 8(%rsp)		# smalldens
	movsd	%xmm2, 16(%rsp)		# smallpres
	movsd	%xmm3, 24(%rsp)		# cvisc

	leaq	320(%rsp), %rax		# flat base
	leaq	2(%r12), %rcx		# n+2
	leaq	(%rax,%rcx,8), %rdx	# left base = flat + 8(n+2)
	movq	%rdx, 32(%rsp)
	imulq	$56, %rcx, %rsi
	addq	%rdx, %rsi		# right base = left + 56(n+2)
	movq	%rsi, 40(%rsp)

	# ---------------- Step 1: flattening ----------------
	xorl	%r10d, %r10d		# idx = c+1, c = -1..n
.Lflat:
	leaq	2(%r10), %rax
	imulq	$56, %rax, %rax
	leaq	(%r13,%rax), %rsi	# rsi = address of primitive cell c

	movsd	88(%rsi), %xmm0		# p[c+1]
	subsd	-24(%rsi), %xmm0	# p[c+1]-p[c-1]
	xorpd	%xmm1, %xmm1
	subsd	%xmm0, %xmm1
	maxsd	%xmm1, %xmm0		# d1 = |...|

	movsd	144(%rsi), %xmm2	# p[c+2]
	subsd	-80(%rsi), %xmm2	# p[c+2]-p[c-2]
	xorpd	%xmm3, %xmm3
	subsd	%xmm2, %xmm3
	maxsd	%xmm3, %xmm2		# d2 = |...|
	maxsd	.LC_1e99(%rip), %xmm2

	movapd	%xmm0, %xmm3
	divsd	%xmm2, %xmm3		# b = d1/max(d2,1e-99)

	movsd	40(%rsi), %xmm4	# gamma[c]
	mulsd	32(%rsi), %xmm4	# gamma*p
	movapd	%xmm0, %xmm5
	divsd	%xmm4, %xmm5		# z = d1/(gamma*p)

	movsd	.LC_085(%rip), %xmm6
	subsd	%xmm3, %xmm6
	divsd	.LC_010(%rip), %xmm6
	minsd	.LC_1(%rip), %xmm6
	xorpd	%xmm7, %xmm7
	maxsd	%xmm7, %xmm6		# a

	movsd	64(%rsi), %xmm9		# u[c+1]
	ucomisd	8(%rsi), %xmm9		# compare with u[c]
	jae	.Lflat_one
	movsd	.LC_075(%rip), %xmm10
	subsd	%xmm5, %xmm10
	divsd	.LC_050(%rip), %xmm10
	minsd	.LC_1(%rip), %xmm10
	maxsd	%xmm6, %xmm10		# g
	jmp	.Lflat_store
.Lflat_one:
	movsd	.LC_1(%rip), %xmm10
.Lflat_store:
	minsd	.LC_1(%rip), %xmm10
	movsd	%xmm10, 320(%rsp,%r10,8)
	incq	%r10
	leaq	2(%r12), %rax
	cmpq	%rax, %r10
	jl	.Lflat

	# ---------------- Step 2: face states ----------------
	xorl	%r10d, %r10d		# idx = c+1
.Lrec_cell:
	xorl	%r11d, %r11d		# k
.Lrec_k:
	imulq	$56, %r10, %rax
	leaq	(%r13,%rax), %rsi
	leaq	(%rsi,%r11,8), %rsi	# rsi -> s0 of (cell c-2, variable k)

	movsd	0(%rsi), %xmm0		# s0
	movsd	56(%rsi), %xmm1		# s1
	movsd	112(%rsi), %xmm2	# s2
	movsd	168(%rsi), %xmm3	# s3
	movsd	224(%rsi), %xmm4	# s4

	# b1
	movapd	%xmm1, %xmm5
	addsd	%xmm1, %xmm5		# 2s1
	movapd	%xmm0, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm2, %xmm6		# D1 = s0-2s1+s2
	movapd	%xmm1, %xmm5
	mulsd	.LC_4(%rip), %xmm5
	movapd	%xmm0, %xmm7
	subsd	%xmm5, %xmm7
	movapd	%xmm2, %xmm5
	mulsd	.LC_3(%rip), %xmm5
	addsd	%xmm5, %xmm7		# E1 = s0-4s1+3s2
	mulsd	%xmm6, %xmm6
	mulsd	.LC_1312(%rip), %xmm6
	mulsd	%xmm7, %xmm7
	mulsd	.LC_025(%rip), %xmm7
	addsd	%xmm7, %xmm6		# b1
	movsd	%xmm6, 64(%rsp)

	# b2
	movapd	%xmm2, %xmm5
	addsd	%xmm2, %xmm5		# 2s2
	movapd	%xmm1, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm3, %xmm6		# D2 = s1-2s2+s3
	movapd	%xmm1, %xmm7
	subsd	%xmm3, %xmm7		# E2 = s1-s3
	mulsd	%xmm6, %xmm6
	mulsd	.LC_1312(%rip), %xmm6
	mulsd	%xmm7, %xmm7
	mulsd	.LC_025(%rip), %xmm7
	addsd	%xmm7, %xmm6		# b2
	movsd	%xmm6, 72(%rsp)

	# b3
	movapd	%xmm3, %xmm5
	addsd	%xmm3, %xmm5		# 2s3
	movapd	%xmm2, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm4, %xmm6		# D3 = s2-2s3+s4
	movapd	%xmm2, %xmm7
	mulsd	.LC_3(%rip), %xmm7
	movapd	%xmm3, %xmm5
	mulsd	.LC_4(%rip), %xmm5
	subsd	%xmm5, %xmm7
	addsd	%xmm4, %xmm7		# E3 = 3s2-4s3+s4
	mulsd	%xmm6, %xmm6
	mulsd	.LC_1312(%rip), %xmm6
	mulsd	%xmm7, %xmm7
	mulsd	.LC_025(%rip), %xmm7
	addsd	%xmm7, %xmm6		# b3
	movsd	%xmm6, 80(%rsp)

	# tau = |b1 - b3|
	movsd	64(%rsp), %xmm5
	subsd	%xmm6, %xmm5
	xorpd	%xmm7, %xmm7
	subsd	%xmm5, %xmm7
	maxsd	%xmm7, %xmm5		# tau
	movsd	%xmm5, 88(%rsp)

	# c1, c2, c3
	movsd	64(%rsp), %xmm6
	addsd	.LC_1e36(%rip), %xmm6
	movapd	%xmm5, %xmm7
	divsd	%xmm6, %xmm7
	addsd	.LC_1(%rip), %xmm7
	movsd	%xmm7, 96(%rsp)

	movsd	72(%rsp), %xmm6
	addsd	.LC_1e36(%rip), %xmm6
	movapd	%xmm5, %xmm7
	divsd	%xmm6, %xmm7
	addsd	.LC_1(%rip), %xmm7
	movsd	%xmm7, 104(%rsp)

	movsd	80(%rsp), %xmm6
	addsd	.LC_1e36(%rip), %xmm6
	movapd	%xmm5, %xmm7
	divsd	%xmm6, %xmm7
	addsd	.LC_1(%rip), %xmm7
	movsd	%xmm7, 112(%rsp)

	# weights
	movsd	96(%rsp), %xmm5		# c1
	movsd	104(%rsp), %xmm6	# c2
	movsd	112(%rsp), %xmm7	# c3
	# right weights (0.1, 0.6, 0.3)*c
	movapd	%xmm5, %xmm8
	mulsd	.LC_01(%rip), %xmm8
	movsd	%xmm8, 120(%rsp)	# wr1
	movapd	%xmm6, %xmm8
	mulsd	.LC_06(%rip), %xmm8
	movsd	%xmm8, 128(%rsp)	# wr2
	movapd	%xmm7, %xmm8
	mulsd	.LC_03(%rip), %xmm8
	movsd	%xmm8, 136(%rsp)	# wr3
	movsd	120(%rsp), %xmm8
	addsd	128(%rsp), %xmm8
	addsd	136(%rsp), %xmm8
	mulsd	.LC_6(%rip), %xmm8
	movsd	%xmm8, 168(%rsp)	# 6*sum(wr)
	# left weights (0.3, 0.6, 0.1)*c
	movapd	%xmm5, %xmm8
	mulsd	.LC_03(%rip), %xmm8
	movsd	%xmm8, 144(%rsp)	# wl1
	movapd	%xmm6, %xmm8
	mulsd	.LC_06(%rip), %xmm8
	movsd	%xmm8, 152(%rsp)	# wl2
	movapd	%xmm7, %xmm8
	mulsd	.LC_01(%rip), %xmm8
	movsd	%xmm8, 160(%rsp)	# wl3
	movsd	144(%rsp), %xmm8
	addsd	152(%rsp), %xmm8
	addsd	160(%rsp), %xmm8
	mulsd	.LC_6(%rip), %xmm8
	movsd	%xmm8, 176(%rsp)	# 6*sum(wl)

	# reload stencil
	movsd	0(%rsi), %xmm0
	movsd	56(%rsi), %xmm1
	movsd	112(%rsi), %xmm2
	movsd	168(%rsi), %xmm3
	movsd	224(%rsi), %xmm4

	# P1 = 2s0-7s1+11s2 (xmm5), P2 = -s1+5s2+2s3 (xmm6), P3 = 2s2+5s3-s4 (xmm7)
	movapd	%xmm0, %xmm5
	addsd	%xmm0, %xmm5
	movapd	%xmm1, %xmm6
	mulsd	.LC_7(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	.LC_11(%rip), %xmm6
	addsd	%xmm6, %xmm5

	movapd	%xmm2, %xmm6
	mulsd	.LC_5(%rip), %xmm6
	movapd	%xmm3, %xmm7
	addsd	%xmm3, %xmm7
	addsd	%xmm7, %xmm6
	subsd	%xmm1, %xmm6

	movapd	%xmm2, %xmm7
	addsd	%xmm2, %xmm7
	movapd	%xmm3, %xmm8
	mulsd	.LC_5(%rip), %xmm8
	addsd	%xmm8, %xmm7
	subsd	%xmm4, %xmm7

	# NR = wr1*P1 + wr2*P2 + wr3*P3 ; r_raw = NR / (6 sum wr)
	movsd	120(%rsp), %xmm8
	mulsd	%xmm5, %xmm8
	movsd	128(%rsp), %xmm9
	mulsd	%xmm6, %xmm9
	addsd	%xmm9, %xmm8
	movsd	136(%rsp), %xmm9
	mulsd	%xmm7, %xmm9
	addsd	%xmm9, %xmm8
	divsd	168(%rsp), %xmm8
	movsd	%xmm8, 184(%rsp)	# r_raw

	# Q1 = -s0+5s1+2s2 (xmm5), Q2 = 2s1+5s2-s3 (xmm6), Q3 = 11s2-7s3+2s4 (xmm7)
	movapd	%xmm1, %xmm5
	mulsd	.LC_5(%rip), %xmm5
	movapd	%xmm2, %xmm6
	addsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	subsd	%xmm0, %xmm5

	movapd	%xmm1, %xmm6
	addsd	%xmm1, %xmm6
	movapd	%xmm2, %xmm7
	mulsd	.LC_5(%rip), %xmm7
	addsd	%xmm7, %xmm6
	subsd	%xmm3, %xmm6

	movapd	%xmm2, %xmm7
	mulsd	.LC_11(%rip), %xmm7
	movapd	%xmm3, %xmm8
	mulsd	.LC_7(%rip), %xmm8
	subsd	%xmm8, %xmm7
	movapd	%xmm4, %xmm8
	addsd	%xmm4, %xmm8
	addsd	%xmm8, %xmm7

	# NL = wl1*Q1 + wl2*Q2 + wl3*Q3 ; l_raw = NL / (6 sum wl)
	movsd	144(%rsp), %xmm8
	mulsd	%xmm5, %xmm8
	movsd	152(%rsp), %xmm9
	mulsd	%xmm6, %xmm9
	addsd	%xmm9, %xmm8
	movsd	160(%rsp), %xmm9
	mulsd	%xmm7, %xmm9
	addsd	%xmm9, %xmm8
	divsd	176(%rsp), %xmm8	# l_raw in xmm8

	# blend with flat
	movsd	320(%rsp,%r10,8), %xmm9	# flat[c]
	movsd	.LC_1(%rip), %xmm10
	subsd	%xmm9, %xmm10		# 1 - flat
	movapd	%xmm2, %xmm11
	mulsd	%xmm10, %xmm11		# (1-flat)*s2
	mulsd	%xmm9, %xmm8
	addsd	%xmm11, %xmm8		# l
	movsd	184(%rsp), %xmm12
	mulsd	%xmm9, %xmm12
	addsd	%xmm11, %xmm12		# r

	# if (r - s2)*(s2 - l) <= 0 : l = r = s2
	movapd	%xmm12, %xmm13
	subsd	%xmm2, %xmm13
	movapd	%xmm2, %xmm14
	subsd	%xmm8, %xmm14
	mulsd	%xmm14, %xmm13
	xorpd	%xmm15, %xmm15
	ucomisd	%xmm15, %xmm13
	ja	.Lnoclamp
	movapd	%xmm2, %xmm8
	movapd	%xmm2, %xmm12
.Lnoclamp:
	# store left[c][k] = l, right[c][k] = r
	imulq	$56, %r10, %rax
	movq	32(%rsp), %rdx
	addq	%rax, %rdx
	movsd	%xmm8, (%rdx,%r11,8)
	movq	40(%rsp), %rdx
	addq	%rax, %rdx
	movsd	%xmm12, (%rdx,%r11,8)

	incq	%r11
	cmpq	$7, %r11
	jl	.Lrec_k

	# clamp rho and p in left[c] and right[c]
	imulq	$56, %r10, %rax
	movq	32(%rsp), %rdx
	addq	%rax, %rdx
	movsd	(%rdx), %xmm0
	maxsd	8(%rsp), %xmm0
	movsd	%xmm0, (%rdx)
	movsd	32(%rdx), %xmm0
	maxsd	16(%rsp), %xmm0
	movsd	%xmm0, 32(%rdx)
	movq	40(%rsp), %rdx
	addq	%rax, %rdx
	movsd	(%rdx), %xmm0
	maxsd	8(%rsp), %xmm0
	movsd	%xmm0, (%rdx)
	movsd	32(%rdx), %xmm0
	maxsd	16(%rsp), %xmm0
	movsd	%xmm0, 32(%rdx)

	incq	%r10
	leaq	2(%r12), %rax
	cmpq	%rax, %r10
	jl	.Lrec_cell

	# ---------------- Steps 3 and 4: fluxes ----------------
	xorl	%r10d, %r10d		# face f
.Lface:
	imulq	$56, %r10, %rax
	movq	40(%rsp), %rdi
	addq	%rax, %rdi		# rdi -> L = right[f-1]
	movq	32(%rsp), %rsi
	addq	%rax, %rsi
	addq	$56, %rsi		# rsi -> R = left[f]

	# tiny check
	movsd	(%rdi), %xmm0
	minsd	(%rsi), %xmm0
	minsd	32(%rdi), %xmm0
	minsd	32(%rsi), %xmm0
	ucomisd	0(%rsp), %xmm0
	jb	.Lzero

	STATE	%rdi, 136, 216, 104	# L: U at 136, F at 216, c at 104
	STATE	%rsi, 176, 256, 112	# R: U at 176, F at 256, c at 112

	# SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR)
	movsd	8(%rdi), %xmm0
	subsd	104(%rsp), %xmm0
	movsd	8(%rsi), %xmm1
	subsd	112(%rsp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	8(%rdi), %xmm2
	addsd	104(%rsp), %xmm2
	movsd	8(%rsi), %xmm3
	addsd	112(%rsp), %xmm3
	maxsd	%xmm3, %xmm2
	movsd	%xmm0, 120(%rsp)	# SL
	movsd	%xmm2, 128(%rsp)	# SR

	# hybrid branch
	testq	%r15, %r15
	je	.Lnohyb
	cmpq	$0, (%r14,%r10,8)
	jne	.Lhyb
	cmpq	$0, 8(%r14,%r10,8)
	jne	.Lhyb
	jmp	.Lnohyb

.Lhyb:
	movsd	120(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	ja	.Lcopy_L
	movsd	128(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jb	.Lcopy_R
	# mixed formula
	movsd	128(%rsp), %xmm0	# SR
	movsd	120(%rsp), %xmm1	# SL
	movapd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2		# SR*SL
	movapd	%xmm0, %xmm3
	subsd	%xmm1, %xmm3		# SR-SL
	xorl	%r9d, %r9d
.Lmix:
	movsd	216(%rsp,%r9,8), %xmm4	# FL[i]
	mulsd	%xmm0, %xmm4		# SR*FL
	movsd	256(%rsp,%r9,8), %xmm5	# FR[i]
	mulsd	%xmm1, %xmm5		# SL*FR
	subsd	%xmm5, %xmm4
	movsd	176(%rsp,%r9,8), %xmm5	# UR[i]
	subsd	136(%rsp,%r9,8), %xmm5	# UR-UL
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm4
	divsd	%xmm3, %xmm4
	movsd	%xmm4, 64(%rsp,%r9,8)
	incq	%r9
	cmpq	$5, %r9
	jl	.Lmix
	jmp	.Lvisc

.Lnohyb:
	movsd	120(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.Lcopy_L
	movsd	128(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jb	.Lcopy_R
	jmp	.Lhllc

.Lcopy_L:
	leaq	216(%rsp), %rdx
	jmp	.Lcopy
.Lcopy_R:
	leaq	256(%rsp), %rdx
.Lcopy:
	xorl	%r9d, %r9d
.Lcopy_loop:
	movsd	(%rdx,%r9,8), %xmm0
	movsd	%xmm0, 64(%rsp,%r9,8)
	incq	%r9
	cmpq	$5, %r9
	jl	.Lcopy_loop
	jmp	.Lvisc

.Lhllc:
	# lm = rhoL*(SL-uL) (xmm2), rm = rhoR*(SR-uR) (xmm5)
	movsd	120(%rsp), %xmm0	# SL
	movsd	8(%rdi), %xmm1		# uL
	movapd	%xmm0, %xmm2
	subsd	%xmm1, %xmm2
	mulsd	(%rdi), %xmm2
	movsd	128(%rsp), %xmm3	# SR
	movsd	8(%rsi), %xmm4		# uR
	movapd	%xmm3, %xmm5
	subsd	%xmm4, %xmm5
	mulsd	(%rsi), %xmm5
	# qs = (rm*uR - lm*uL + pL - pR)/(rm - lm)
	movapd	%xmm5, %xmm6
	mulsd	%xmm4, %xmm6
	movapd	%xmm2, %xmm7
	mulsd	%xmm1, %xmm7
	subsd	%xmm7, %xmm6
	addsd	32(%rdi), %xmm6
	subsd	32(%rsi), %xmm6
	movapd	%xmm5, %xmm7
	subsd	%xmm2, %xmm7
	divsd	%xmm7, %xmm6		# qs
	# ps = lm*(qs-uL) + pL
	movapd	%xmm6, %xmm8
	subsd	%xmm1, %xmm8
	mulsd	%xmm2, %xmm8
	addsd	32(%rdi), %xmm8		# ps
	movsd	%xmm6, 296(%rsp)
	movsd	%xmm8, 304(%rsp)
	# choose K
	xorpd	%xmm9, %xmm9
	ucomisd	%xmm9, %xmm6
	jae	.Lhk_L
	movq	%rsi, %rax
	leaq	176(%rsp), %rdx
	leaq	256(%rsp), %r11
	movsd	128(%rsp), %xmm10	# S = SR
	jmp	.Lhk_go
.Lhk_L:
	movq	%rdi, %rax
	leaq	136(%rsp), %rdx
	leaq	216(%rsp), %r11
	movsd	120(%rsp), %xmm10	# S = SL
.Lhk_go:
	movsd	296(%rsp), %xmm12	# qs
	movsd	304(%rsp), %xmm13	# ps
	movsd	8(%rax), %xmm0		# uK
	movapd	%xmm10, %xmm1
	subsd	%xmm0, %xmm1		# nk = S-uK
	movapd	%xmm10, %xmm2
	subsd	%xmm12, %xmm2		# dk = S-qs
	movapd	%xmm1, %xmm11
	divsd	%xmm2, %xmm11		# t = nk/dk
	movsd	(%rax), %xmm3		# rhoK
	mulsd	%xmm11, %xmm3		# Us0
	movapd	%xmm3, %xmm4
	mulsd	%xmm12, %xmm4		# Us1
	movsd	16(%rdx), %xmm5
	mulsd	%xmm11, %xmm5		# Us2
	movsd	24(%rdx), %xmm6
	mulsd	%xmm11, %xmm6		# Us3
	movsd	32(%rdx), %xmm7
	mulsd	%xmm1, %xmm7		# U4K*nk
	movapd	%xmm13, %xmm8
	mulsd	%xmm12, %xmm8		# ps*qs
	addsd	%xmm8, %xmm7
	movsd	32(%rax), %xmm8		# pK
	mulsd	%xmm0, %xmm8		# pK*uK
	subsd	%xmm8, %xmm7
	divsd	%xmm2, %xmm7		# Us4
	# F = F_K + S*(Us - U_K)
	movapd	%xmm3, %xmm9
	subsd	0(%rdx), %xmm9
	mulsd	%xmm10, %xmm9
	addsd	0(%r11), %xmm9
	movsd	%xmm9, 64(%rsp)
	movapd	%xmm4, %xmm9
	subsd	8(%rdx), %xmm9
	mulsd	%xmm10, %xmm9
	addsd	8(%r11), %xmm9
	movsd	%xmm9, 72(%rsp)
	movapd	%xmm5, %xmm9
	subsd	16(%rdx), %xmm9
	mulsd	%xmm10, %xmm9
	addsd	16(%r11), %xmm9
	movsd	%xmm9, 80(%rsp)
	movapd	%xmm6, %xmm9
	subsd	24(%rdx), %xmm9
	mulsd	%xmm10, %xmm9
	addsd	24(%r11), %xmm9
	movsd	%xmm9, 88(%rsp)
	movapd	%xmm7, %xmm9
	subsd	32(%rdx), %xmm9
	mulsd	%xmm10, %xmm9
	addsd	32(%r11), %xmm9
	movsd	%xmm9, 96(%rsp)
	jmp	.Lvisc

.Lzero:
	xorpd	%xmm0, %xmm0
	xorl	%r9d, %r9d
.Lz_loop:
	movsd	%xmm0, 64(%rsp,%r9,8)
	incq	%r9
	cmpq	$5, %r9
	jl	.Lz_loop

	# ---------------- Step 4: artificial viscosity ----------------
.Lvisc:
	movsd	24(%rsp), %xmm0		# cvisc
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	je	.Lstore
	leaq	2(%r10), %rax
	imulq	$56, %rax, %rax
	leaq	(%r13,%rax), %rdi	# A = cell f-1 (raw)
	leaq	56(%rdi), %rsi		# B = cell f (raw)
	CVEC	%rdi, 136
	CVEC	%rsi, 176
	movsd	8(%rdi), %xmm0
	subsd	8(%rsi), %xmm0		# uA-uB
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	24(%rsp), %xmm0		# nu
	xorl	%r9d, %r9d
.Lvloop:
	movsd	136(%rsp,%r9,8), %xmm1
	subsd	176(%rsp,%r9,8), %xmm1	# C_A - C_B
	mulsd	%xmm0, %xmm1
	addsd	64(%rsp,%r9,8), %xmm1
	movsd	%xmm1, 64(%rsp,%r9,8)
	incq	%r9
	cmpq	$5, %r9
	jl	.Lvloop

	# store the 5 flux components of face f
.Lstore:
	imulq	$40, %r10, %rax
	leaq	(%rbx,%rax), %rdx
	xorl	%r9d, %r9d
.Lsloop:
	movsd	64(%rsp,%r9,8), %xmm0
	movsd	%xmm0, (%rdx,%r9,8)
	incq	%r9
	cmpq	$5, %r9
	jl	.Lsloop

	incq	%r10
	cmpq	%r12, %r10
	jle	.Lface

	# ---------------- epilogue ----------------
	leaq	-40(%rbp), %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	ni_faceflux, .-ni_faceflux

	.section	.rodata
	.align	8
.LC_1:		.double	1.0
.LC_05:		.double	0.5
.LC_025:	.double	0.25
.LC_3:		.double	3.0
.LC_4:		.double	4.0
.LC_5:		.double	5.0
.LC_6:		.double	6.0
.LC_7:		.double	7.0
.LC_11:		.double	11.0
.LC_085:	.double	0.85
.LC_010:	.double	0.10
.LC_075:	.double	0.75
.LC_050:	.double	0.50
.LC_1e99:	.double	1e-99
.LC_1e36:	.double	1e-36
.LC_1312:	.double	1.0833333333333333
.LC_01:		.double	0.1
.LC_06:		.double	0.6
.LC_03:		.double	0.3

	.section	.note.GNU-stack,"",@progbits
