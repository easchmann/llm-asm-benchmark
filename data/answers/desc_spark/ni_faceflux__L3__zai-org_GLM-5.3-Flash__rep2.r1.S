# ===========================================================================
#  ni_faceflux(n, q, shock, hybrid, tiny, smalldens, smallpres, cvisc, flux)
#
#  x86-64 Linux, System V ABI, GNU assembler, AT&T syntax.
#  Scalar SSE2 implementation.  No external calls, no AVX-512.
#
#  Stack frame after prologue (%rsp = FRM):
#     +0   hybrid      +8  tiny        +16 smalldens
#     +24  smallpres   +32 cvisc
#     +40  U_L[5]   +80 U_R[5]   +120 F_L[5]   +160 F_R[5]   (face temps)
#     +232 SB: per-cell scratch blocks, stride 128:
#          block j (cell c = j-1): +0 flattening coefficient,
#          +8 right-face state (rho,u,v,w,p,gamma,e),
#          +64 left-face state (rho,u,v,w,p,gamma,e)
# ===========================================================================
	.section .rodata
	.align 16
LC_ABS:		.quad 0x7fffffffffffffff, 0x7fffffffffffffff
LC_ZERO:	.double 0.0, 0.0
LC_ONES:	.double 1.0, 1.0
	.align 16
LC_HALF:	.double 0.5, 0.5
LC_T1312:	.double 1.0833333333333333, 1.0833333333333333
LC_QUART:	.double 0.25, 0.25
LC_SIXTH:	.double 0.16666666666666666, 0.16666666666666666
LC_TWO:		.double 2.0, 2.0
LC_THREE:	.double 3.0, 3.0
LC_FOUR:	.double 4.0, 4.0
LC_FIVE:	.double 5.0, 5.0
LC_SEVEN:	.double 7.0, 7.0
LC_ELEVEN:	.double 11.0, 11.0
LC_W1:		.double 0.1, 0.1
LC_W2:		.double 0.6, 0.6
LC_W3:		.double 0.3, 0.3
LC_E36:		.double 1e-36, 1e-36
LC_E99:		.double 1e-99, 1e-99
	.align 16
LC_PT85:	.double 0.85, 0.85
LC_PT75:	.double 0.75, 0.75
	.align 16
LC_PT1:		.double 0.1, 0.1
LC_PT5:		.double 0.5, 0.5

	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function

# ---------------------------------------------------------------------------
#  WENOVAR off : one variable WENO-Z reconstruction for cell c.
#    in:  %rsi = q base (var 0) of cell c, %rbp = cell block base
#    out: right value stored at off+8(%rbp), left at off+64(%rbp)
# ---------------------------------------------------------------------------
.macro WENOVAR off
	movsd	\off-112(%rsi), %xmm0		# s0 (cell c-2)
	movsd	\off-56(%rsi), %xmm1		# s1 (c-1)
	movsd	\off(%rsi), %xmm2		# s2 (c)
	movsd	\off+56(%rsi), %xmm3		# s3 (c+1)
	movsd	\off+112(%rsi), %xmm4		# s4 (c+2)
	movsd	(%rbp), %xmm13			# flattening coefficient
	# ---- b1 -> %xmm5
	movsd	%xmm1, %xmm8
	addsd	%xmm1, %xmm8			# 2 s1
	movsd	%xmm0, %xmm14
	subsd	%xmm8, %xmm14			# s0-2s1
	addsd	%xmm2, %xmm14
	mulsd	%xmm14, %xmm14
	mulsd	LC_T1312(%rip), %xmm14
	movsd	%xmm0, %xmm15
	movsd	%xmm1, %xmm8
	addsd	%xmm1, %xmm8
	addsd	%xmm1, %xmm8
	addsd	%xmm1, %xmm8			# 4 s1
	subsd	%xmm8, %xmm15			# s0-4s1
	movsd	%xmm2, %xmm8
	addsd	%xmm2, %xmm8
	addsd	%xmm2, %xmm8			# 3 s2
	addsd	%xmm8, %xmm15
	mulsd	%xmm15, %xmm15
	mulsd	LC_QUART(%rip), %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, %xmm5			# b1
	# ---- b2 -> %xmm6
	movsd	%xmm2, %xmm8
	addsd	%xmm2, %xmm8			# 2 s2
	movsd	%xmm1, %xmm14
	subsd	%xmm8, %xmm14			# s1-2s2
	addsd	%xmm3, %xmm14
	mulsd	%xmm14, %xmm14
	mulsd	LC_T1312(%rip), %xmm14
	movsd	%xmm1, %xmm15
	subsd	%xmm3, %xmm15			# s1-s3
	mulsd	%xmm15, %xmm15
	mulsd	LC_QUART(%rip), %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, %xmm6			# b2
	# ---- b3 -> %xmm7
	movsd	%xmm3, %xmm8
	addsd	%xmm3, %xmm8			# 2 s3
	movsd	%xmm2, %xmm14
	subsd	%xmm8, %xmm14			# s2-2s3
	addsd	%xmm4, %xmm14
	mulsd	%xmm14, %xmm14
	mulsd	LC_T1312(%rip), %xmm14
	movsd	%xmm3, %xmm8
	addsd	%xmm3, %xmm8
	addsd	%xmm3, %xmm8			# 4 s3
	movsd	%xmm2, %xmm15
	addsd	%xmm2, %xmm15
	addsd	%xmm2, %xmm15			# 3 s2
	subsd	%xmm8, %xmm15			# 3s2-4s3
	addsd	%xmm4, %xmm15			# + s4
	mulsd	%xmm15, %xmm15
	mulsd	LC_QUART(%rip), %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, %xmm7			# b3
	# ---- tau = |b1-b3|,  c_k = 1 + tau/(b_k+1e-36)
	movsd	%xmm5, %xmm8
	subsd	%xmm7, %xmm8
	andpd	LC_ABS(%rip), %xmm8		# tau
	addsd	LC_E36(%rip), %xmm5
	movsd	%xmm8, %xmm14
	divsd	%xmm5, %xmm14
	addsd	LC_ONES(%rip), %xmm14
	movsd	%xmm14, %xmm9			# c1
	addsd	LC_E36(%rip), %xmm6
	movsd	%xmm8, %xmm14
	divsd	%xmm6, %xmm14
	addsd	LC_ONES(%rip), %xmm14
	movsd	%xmm14, %xmm10			# c2
	addsd	LC_E36(%rip), %xmm7
	movsd	%xmm8, %xmm14
	divsd	%xmm7, %xmm14
	addsd	LC_ONES(%rip), %xmm14
	movsd	%xmm14, %xmm11			# c3
	# ---- right-face value -> %xmm12
	movsd	%xmm1, %xmm15
	mulsd	LC_SEVEN(%rip), %xmm15
	movsd	%xmm0, %xmm8
	mulsd	LC_TWO(%rip), %xmm8
	subsd	%xmm15, %xmm8			# 2s0-7s1
	movsd	%xmm2, %xmm15
	mulsd	LC_ELEVEN(%rip), %xmm15
	addsd	%xmm15, %xmm8
	mulsd	LC_SIXTH(%rip), %xmm8		# P1
	mulsd	%xmm9, %xmm8
	mulsd	LC_W1(%rip), %xmm8
	movsd	%xmm8, %xmm12
	movsd	%xmm2, %xmm8
	mulsd	LC_FIVE(%rip), %xmm8
	subsd	%xmm1, %xmm8			# 5s2-s1
	movsd	%xmm3, %xmm15
	mulsd	LC_TWO(%rip), %xmm15
	addsd	%xmm15, %xmm8
	mulsd	LC_SIXTH(%rip), %xmm8		# P2
	mulsd	%xmm10, %xmm8
	mulsd	LC_W2(%rip), %xmm8
	addsd	%xmm8, %xmm12
	movsd	%xmm2, %xmm8
	mulsd	LC_TWO(%rip), %xmm8
	movsd	%xmm3, %xmm15
	mulsd	LC_FIVE(%rip), %xmm15
	addsd	%xmm15, %xmm8
	subsd	%xmm4, %xmm8			# 2s2+5s3-s4
	mulsd	LC_SIXTH(%rip), %xmm8		# P3
	mulsd	%xmm11, %xmm8
	mulsd	LC_W3(%rip), %xmm8
	addsd	%xmm8, %xmm12
	movsd	%xmm9, %xmm8
	mulsd	LC_W1(%rip), %xmm8
	movsd	%xmm10, %xmm14
	mulsd	LC_W2(%rip), %xmm14
	addsd	%xmm14, %xmm8
	movsd	%xmm11, %xmm14
	mulsd	LC_W3(%rip), %xmm14
	addsd	%xmm14, %xmm8			# 0.1c1+0.6c2+0.3c3
	divsd	%xmm8, %xmm12			# right value
	# ---- left-face value -> %xmm5
	movsd	%xmm1, %xmm8
	mulsd	LC_FIVE(%rip), %xmm8
	subsd	%xmm0, %xmm8			# 5s1-s0
	movsd	%xmm2, %xmm15
	mulsd	LC_TWO(%rip), %xmm15
	addsd	%xmm15, %xmm8
	mulsd	LC_SIXTH(%rip), %xmm8		# Q1
	mulsd	%xmm9, %xmm8
	mulsd	LC_W3(%rip), %xmm8		# 0.3 c1
	movsd	%xmm8, %xmm5
	movsd	%xmm1, %xmm8
	mulsd	LC_TWO(%rip), %xmm8
	movsd	%xmm2, %xmm15
	mulsd	LC_FIVE(%rip), %xmm15
	addsd	%xmm15, %xmm8
	subsd	%xmm3, %xmm8			# 2s1+5s2-s3
	mulsd	LC_SIXTH(%rip), %xmm8		# Q2
	mulsd	%xmm10, %xmm8
	mulsd	LC_W2(%rip), %xmm8
	addsd	%xmm8, %xmm5
	movsd	%xmm2, %xmm8
	mulsd	LC_ELEVEN(%rip), %xmm8
	movsd	%xmm3, %xmm15
	mulsd	LC_SEVEN(%rip), %xmm15
	subsd	%xmm15, %xmm8
	movsd	%xmm4, %xmm15
	mulsd	LC_TWO(%rip), %xmm15
	addsd	%xmm15, %xmm8			# 11s2-7s3+2s4
	mulsd	LC_SIXTH(%rip), %xmm8		# Q3
	mulsd	%xmm11, %xmm8
	mulsd	LC_W1(%rip), %xmm8		# 0.1 c3
	addsd	%xmm8, %xmm5
	movsd	%xmm9, %xmm8
	mulsd	LC_W3(%rip), %xmm8
	movsd	%xmm10, %xmm14
	mulsd	LC_W2(%rip), %xmm14
	addsd	%xmm14, %xmm8
	movsd	%xmm11, %xmm14
	mulsd	LC_W1(%rip), %xmm14
	addsd	%xmm14, %xmm8			# 0.3c1+0.6c2+0.1c3
	divsd	%xmm8, %xmm5			# left value
	# ---- mix with cell value: v' = coef*v + (1-coef)*s2
	mulsd	%xmm13, %xmm12
	movsd	LC_ONES(%rip), %xmm8
	subsd	%xmm13, %xmm8			# 1 - coef
	mulsd	%xmm2, %xmm8			# (1-coef)*s2
	addsd	%xmm8, %xmm12
	mulsd	%xmm13, %xmm5
	addsd	%xmm8, %xmm5
	# ---- limiter: if (R-s2)*(s2-L) <= 0 -> both = s2
	movsd	%xmm12, %xmm14
	subsd	%xmm2, %xmm14			# right - s2
	movsd	%xmm2, %xmm15
	subsd	%xmm5, %xmm15			# s2 - left
	mulsd	%xmm15, %xmm14
	xorpd	%xmm15, %xmm15
	comisd	%xmm15, %xmm14
	ja	.Lkeep\@
	movsd	%xmm2, %xmm12
	movsd	%xmm2, %xmm5
.Lkeep\@:
	movsd	%xmm12, \off+8(%rbp)		# right-face state
	movsd	%xmm5, \off+64(%rbp)		# left-face state
.endm

ni_faceflux:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15				# holds frame size for epilogue
	mov	%rdi, %rbx			# n
	mov	%rsi, %r12			# q
	mov	%rdx, %r13			# shock
	mov	%r8,  %r14			# flux
	lea	2(%rdi), %rax			# m = n+2 cells
	shl	$7, %rax			# *128 bytes per block
	add	$232, %rax
	add	$15, %rax
	and	$-16, %rax
	mov	%rax, %r15
	sub	%rax, %rsp
	mov	%rcx, (%rsp)			# hybrid
	movsd	%xmm0, 8(%rsp)			# tiny
	movsd	%xmm1, 16(%rsp)			# smalldens
	movsd	%xmm2, 24(%rsp)			# smallpres
	movsd	%xmm3, 32(%rsp)			# cvisc

# ============================ step 1: flattening ============================
	mov	%rbx, %rcx
	add	$2, %rcx			# cells c = -1 .. n
	lea	232(%rsp), %rbp			# block of cell -1
	lea	112(%r12), %rdx			# q base (var0) of cell -1
.Lflatten:
	movsd	88(%rdx), %xmm0			# p(c+1)
	subsd	-24(%rdx), %xmm0		# - p(c-1)
	andpd	LC_ABS(%rip), %xmm0		# d
	movaps	%xmm0, %xmm2			# copy of d
	movsd	40(%rdx), %xmm1			# gamma(c)
	mulsd	32(%rdx), %xmm1			# gamma*p(c)
	divsd	%xmm1, %xmm2			# z = d/(gamma*p)
	movsd	144(%rdx), %xmm1		# p(c+2)
	subsd	-80(%rdx), %xmm1		# - p(c-2)
	andpd	LC_ABS(%rip), %xmm1
	maxsd	LC_E99(%rip), %xmm1
	divsd	%xmm1, %xmm0			# b = d/max(|dp2|,1e-99)
	movsd	64(%rdx), %xmm1			# u(c+1)
	comisd	8(%rdx), %xmm1			# u(c+1) < u(c) ?
	jb	.Lfl_lo
	movsd	LC_ONES(%rip), %xmm0
	jmp	.Lfl_st
.Lfl_lo:
	movsd	LC_PT85(%rip), %xmm3
	subsd	%xmm0, %xmm3			# 0.85 - b
	divsd	LC_PT1(%rip), %xmm3
	maxsd	LC_ZERO(%rip), %xmm3
	minsd	LC_ONES(%rip), %xmm3		# clamp 0..1
	movsd	LC_PT75(%rip), %xmm4
	subsd	%xmm2, %xmm4			# 0.75 - z
	divsd	LC_PT5(%rip), %xmm4
	minsd	LC_ONES(%rip), %xmm4		# capped at 1
	maxsd	%xmm4, %xmm3			# larger of the two
	movaps	%xmm3, %xmm0
.Lfl_st:
	movsd	%xmm0, (%rbp)
	add	$128, %rbp
	add	$56, %rdx
	dec	%rcx
	jnz	.Lflatten

# ========================== step 2: reconstruction ==========================
	mov	%rbx, %rcx
	add	$2, %rcx
	lea	232(%rsp), %rbp			# block of cell -1
	lea	112(%r12), %rsi			# q base of cell -1
.Lrecon:
	WENOVAR 0
	WENOVAR 8
	WENOVAR 16
	WENOVAR 24
	WENOVAR 32
	WENOVAR 40
	WENOVAR 48
	# floors on density and pressure of both face states
	movsd	8(%rbp), %xmm0
	maxsd	16(%rsp), %xmm0
	movsd	%xmm0, 8(%rbp)
	movsd	64(%rbp), %xmm0
	maxsd	16(%rsp), %xmm0
	movsd	%xmm0, 64(%rbp)
	movsd	40(%rbp), %xmm0
	maxsd	24(%rsp), %xmm0
	movsd	%xmm0, 40(%rbp)
	movsd	96(%rbp), %xmm0
	maxsd	24(%rsp), %xmm0
	movsd	%xmm0, 96(%rbp)
	add	$128, %rbp
	add	$56, %rsi
	dec	%rcx
	jnz	.Lrecon

# ========================= step 3 + 4: faces ================================
	mov	%rbx, %rcx
	inc	%rcx				# n+1 faces
	lea	240(%rsp), %rbp			# left state of face 0 (block(-1)+8)
	lea	112(%r12), %rax			# q base of cell f-1
.Lface:
	lea	184(%rbp), %rdx			# right state = block(f)+64
	# --- if min(rhoL,rhoR,pL,pR) < tiny -> zero flux
	movsd	(%rbp), %xmm0
	minsd	(%rdx), %xmm0
	minsd	32(%rbp), %xmm0
	minsd	32(%rdx), %xmm0
	comisd	8(%rsp), %xmm0
	jb	.Lzflux
	# --- left side conserved (FRM+40..79) and physical flux (FRM+120..159)
	movsd	(%rbp), %xmm0			# rhoL
	movsd	8(%rbp), %xmm1			# uL
	movsd	16(%rbp), %xmm2			# vL
	movsd	24(%rbp), %xmm3			# wL
	movsd	%xmm0, 40(%rsp)
	movaps	%xmm0, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, 48(%rsp)			# rho*u
	movaps	%xmm0, %xmm5
	mulsd	%xmm2, %xmm5
	movsd	%xmm5, 56(%rsp)
	movaps	%xmm0, %xmm5
	mulsd	%xmm3, %xmm5
	movsd	%xmm5, 64(%rsp)
	movaps	%xmm1, %xmm5
	mulsd	%xmm1, %xmm5
	movaps	%xmm2, %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	movaps	%xmm3, %xmm6
	mulsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm5
	mulsd	%xmm0, %xmm5
	mulsd	LC_HALF(%rip), %xmm5
	addsd	48(%rbp), %xmm5			# + e
	movsd	%xmm5, 72(%rsp)			# E
	movsd	48(%rsp), %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 120(%rsp)		# F0 = rho*u*u
	addsd	32(%rbp), %xmm6			# + p
	movsd	%xmm6, 128(%rsp)		# F1
	movsd	56(%rsp), %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 136(%rsp)		# F2
	movsd	64(%rsp), %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 144(%rsp)		# F3
	movsd	72(%rsp), %xmm6
	addsd	32(%rbp), %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 152(%rsp)		# F4 = (E+p)*u
	# --- right side conserved (FRM+80..119) and flux (FRM+160..199)
	movsd	(%rdx), %xmm0			# rhoR
	movsd	8(%rdx), %xmm1			# uR
	movsd	16(%rdx), %xmm2
	movsd	24(%rdx), %xmm3
	movsd	%xmm0, 80(%rsp)
	movaps	%xmm0, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, 88(%rsp)
	movaps	%xmm0, %xmm5
	mulsd	%xmm2, %xmm5
	movsd	%xmm5, 96(%rsp)
	movaps	%xmm0, %xmm5
	mulsd	%xmm3, %xmm5
	movsd	%xmm5, 104(%rsp)
	movaps	%xmm1, %xmm5
	mulsd	%xmm1, %xmm5
	movaps	%xmm2, %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	movaps	%xmm3, %xmm6
	mulsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm5
	mulsd	%xmm0, %xmm5
	mulsd	LC_HALF(%rip), %xmm5
	addsd	48(%rdx), %xmm5
	movsd	%xmm5, 112(%rsp)		# E
	movsd	88(%rsp), %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 160(%rsp)		# F0
	addsd	32(%rdx), %xmm6
	movsd	%xmm6, 168(%rsp)		# F1
	movsd	96(%rsp), %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 176(%rsp)		# F2
	movsd	104(%rsp), %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 184(%rsp)		# F3
	movsd	112(%rsp), %xmm6
	addsd	32(%rdx), %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 192(%rsp)		# F4
	# --- Davis wave speeds: SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR)
	movsd	40(%rbp), %xmm0			# gammaL
	mulsd	32(%rbp), %xmm0
	divsd	(%rbp), %xmm0
	sqrtsd	%xmm0, %xmm0			# cL
	movsd	8(%rbp), %xmm2
	subsd	%xmm0, %xmm2			# uL - cL
	movsd	40(%rdx), %xmm1			# gammaR
	mulsd	32(%rdx), %xmm1
	divsd	(%rdx), %xmm1
	sqrtsd	%xmm1, %xmm1			# cR
	movsd	8(%rdx), %xmm3
	subsd	%xmm1, %xmm3			# uR - cR
	minsd	%xmm3, %xmm2			# SL
	movsd	8(%rbp), %xmm3
	addsd	%xmm0, %xmm3			# uL + cL
	movsd	8(%rdx), %xmm4
	addsd	%xmm1, %xmm4			# uR + cR
	maxsd	%xmm4, %xmm3			# SR
	# --- solver selection
	mov	(%rsp), %rsi			# hybrid
	test	%rsi, %rsi
	jnz	.Lhyb
	xorpd	%xmm0, %xmm0
	comisd	%xmm0, %xmm2			# SL >= 0 -> left flux
	jae	.LuseL
	comisd	%xmm0, %xmm3			# SR < 0 -> right flux
	jb	.LuseR
	jmp	.Lstar
.Lhyb:
	mov	(%r13), %rsi			# shock[cell f-1]
	or	8(%r13), %rsi			# shock[cell f]
	jz	.Lexact
	xorpd	%xmm0, %xmm0
	comisd	%xmm0, %xmm2			# SL > 0 -> left flux
	ja	.LuseL
	comisd	%xmm0, %xmm3			# SR < 0 -> right flux
	jb	.LuseR
	jmp	.Lhll
.Lexact:
	xorpd	%xmm0, %xmm0
	comisd	%xmm0, %xmm2
	jae	.LuseL
	comisd	%xmm0, %xmm3
	jb	.LuseR
	jmp	.Lstar
.LuseL:
	movups	120(%rsp), %xmm0
	movups	%xmm0, (%r14)
	movups	136(%rsp), %xmm0
	movups	%xmm0, 16(%r14)
	movsd	152(%rsp), %xmm0
	movsd	%xmm0, 32(%r14)
	jmp	.Lvisc
.LuseR:
	movups	160(%rsp), %xmm0
	movups	%xmm0, (%r14)
	movups	176(%rsp), %xmm0
	movups	%xmm0, 16(%r14)
	movsd	192(%rsp), %xmm0
	movsd	%xmm0, 32(%r14)
	jmp	.Lvisc
.Lzflux:
	pxor	%xmm0, %xmm0
	movups	%xmm0, (%r14)
	movups	%xmm0, 16(%r14)
	movsd	%xmm0, 32(%r14)
	jmp	.Lvisc
.Lhll:
	# (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL)
	movsd	%xmm3, %xmm8
	mulsd	%xmm2, %xmm8			# SR*SL
	movsd	%xmm3, %xmm9
	subsd	%xmm2, %xmm9			# SR-SL
	movsd	160(%rsp), %xmm0
	mulsd	%xmm2, %xmm0
	movsd	120(%rsp), %xmm1
	mulsd	%xmm3, %xmm1
	subsd	%xmm0, %xmm1
	movsd	80(%rsp), %xmm10
	subsd	40(%rsp), %xmm10
	mulsd	%xmm8, %xmm10
	addsd	%xmm10, %xmm1
	divsd	%xmm9, %xmm1
	movsd	%xmm1, (%r14)
	movsd	168(%rsp), %xmm0
	mulsd	%xmm2, %xmm0
	movsd	128(%rsp), %xmm1
	mulsd	%xmm3, %xmm1
	subsd	%xmm0, %xmm1
	movsd	88(%rsp), %xmm10
	subsd	48(%rsp), %xmm10
	mulsd	%xmm8, %xmm10
	addsd	%xmm10, %xmm1
	divsd	%xmm9, %xmm1
	movsd	%xmm1, 8(%r14)
	movsd	176(%rsp), %xmm0
	mulsd	%xmm2, %xmm0
	movsd	136(%rsp), %xmm1
	mulsd	%xmm3, %xmm1
	subsd	%xmm0, %xmm1
	movsd	96(%rsp), %xmm10
	subsd	56(%rsp), %xmm10
	mulsd	%xmm8, %xmm10
	addsd	%xmm10, %xmm1
	divsd	%xmm9, %xmm1
	movsd	%xmm1, 16(%r14)
	movsd	184(%rsp), %xmm0
	mulsd	%xmm2, %xmm0
	movsd	144(%rsp), %xmm1
	mulsd	%xmm3, %xmm1
	subsd	%xmm0, %xmm1
	movsd	104(%rsp), %xmm10
	subsd	64(%rsp), %xmm10
	mulsd	%xmm8, %xmm10
	addsd	%xmm10, %xmm1
	divsd	%xmm9, %xmm1
	movsd	%xmm1, 24(%r14)
	movsd	192(%rsp), %xmm0
	mulsd	%xmm2, %xmm0
	movsd	152(%rsp), %xmm1
	mulsd	%xmm3, %xmm1
	subsd	%xmm0, %xmm1
	movsd	112(%rsp), %xmm10
	subsd	72(%rsp), %xmm10
	mulsd	%xmm8, %xmm10
	addsd	%xmm10, %xmm1
	divsd	%xmm9, %xmm1
	movsd	%xmm1, 32(%r14)
	jmp	.Lvisc
.Lstar:
	# mL = rhoL*(SL-uL), mR = rhoR*(SR-uR)
	movsd	%xmm2, %xmm10
	subsd	8(%rbp), %xmm10
	mulsd	(%rbp), %xmm10			# mL
	movsd	%xmm3, %xmm11
	subsd	8(%rdx), %xmm11
	mulsd	(%rdx), %xmm11			# mR
	# qs = (mR*uR - mL*uL + pL - pR)/(mR - mL)
	movsd	8(%rdx), %xmm0
	mulsd	%xmm11, %xmm0
	movsd	8(%rbp), %xmm1
	mulsd	%xmm10, %xmm1
	subsd	%xmm1, %xmm0
	addsd	32(%rbp), %xmm0
	subsd	32(%rdx), %xmm0
	subsd	%xmm10, %xmm11
	divsd	%xmm11, %xmm0			# qs
	# ps = mL*(qs-uL) + pL
	movsd	%xmm0, %xmm1
	subsd	8(%rbp), %xmm1
	mulsd	%xmm10, %xmm1
	addsd	32(%rbp), %xmm1			# ps
	# choose side: qs >= 0 -> left (S=SL), else right (S=SR)
	xorpd	%xmm15, %xmm15
	comisd	%xmm15, %xmm0
	jae	.LsideL
	mov	%rdx, %rsi			# right state
	lea	80(%rsp), %r8			# U_R
	lea	160(%rsp), %r9			# F_R
	movsd	%xmm3, %xmm4			# S = SR
	jmp	.Lst2
.LsideL:
	mov	%rbp, %rsi			# left state
	lea	40(%rsp), %r8			# U_L
	lea	120(%rsp), %r9			# F_L
	movsd	%xmm2, %xmm4			# S = SL
.Lst2:
	# k = S - u,  d = S - qs
	movsd	%xmm4, %xmm14
	subsd	8(%rsi), %xmm14			# k
	movsd	%xmm4, %xmm15
	subsd	%xmm0, %xmm15			# d
	# v0: star0 = rho*k/d ; flux = F0 + S*(star0 - U0)
	movsd	(%rsi), %xmm5
	mulsd	%xmm14, %xmm5
	divsd	%xmm15, %xmm5			# star0
	movsd	(%r8), %xmm6
	subsd	%xmm6, %xmm5
	mulsd	%xmm4, %xmm5
	addsd	(%r9), %xmm5
	movsd	%xmm5, (%r14)
	# v1: star1 = star0*qs ; flux = F1 + S*(star1 - U1)
	movsd	(%rsi), %xmm5
	mulsd	%xmm14, %xmm5
	mulsd	%xmm0, %xmm5
	divsd	%xmm15, %xmm5			# star1
	movsd	8(%r8), %xmm6
	subsd	%xmm6, %xmm5
	mulsd	%xmm4, %xmm5
	addsd	8(%r9), %xmm5
	movsd	%xmm5, 8(%r14)
	# v2: star2 = rho*v*k/d
	movsd	(%rsi), %xmm5
	mulsd	16(%rsi), %xmm5
	mulsd	%xmm14, %xmm5
	divsd	%xmm15, %xmm5			# star2
	movsd	16(%r8), %xmm6
	subsd	%xmm6, %xmm5
	mulsd	%xmm4, %xmm5
	addsd	16(%r9), %xmm5
	movsd	%xmm5, 16(%r14)
	# v3: star3 = rho*w*k/d
	movsd	(%rsi), %xmm5
	mulsd	24(%rsi), %xmm5
	mulsd	%xmm14, %xmm5
	divsd	%xmm15, %xmm5			# star3
	movsd	24(%r8), %xmm6
	subsd	%xmm6, %xmm5
	mulsd	%xmm4, %xmm5
	addsd	24(%r9), %xmm5
	movsd	%xmm5, 24(%r14)
	# v4: star4 = (E*k + ps*qs - p*u)/d
	movsd	32(%r8), %xmm5			# E
	mulsd	%xmm14, %xmm5
	mulsd	%xmm0, %xmm1			# ps*qs
	addsd	%xmm1, %xmm5
	movsd	32(%rsi), %xmm6			# p
	mulsd	8(%rsi), %xmm6			# p*u
	subsd	%xmm6, %xmm5
	divsd	%xmm15, %xmm5			# star4
	movsd	32(%r8), %xmm6
	subsd	%xmm6, %xmm5
	mulsd	%xmm4, %xmm5
	addsd	32(%r9), %xmm5
	movsd	%xmm5, 32(%r14)
	# ==================== step 4: artificial viscosity ======================
.Lvisc:
	movsd	32(%rsp), %xmm0			# cvisc
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	je	.Lnextf
	# nu = cvisc * max(uA - uB, 0); A = cell f-1, B = cell f
	movsd	8(%rax), %xmm1			# uA
	subsd	64(%rax), %xmm1			# - uB
	xorpd	%xmm2, %xmm2
	maxsd	%xmm2, %xmm1
	mulsd	%xmm0, %xmm1			# nu
	# v0: nu*(rhoA - rhoB)
	movsd	(%rax), %xmm3
	movsd	56(%rax), %xmm4
	subsd	%xmm4, %xmm3
	mulsd	%xmm1, %xmm3
	addsd	(%r14), %xmm3
	movsd	%xmm3, (%r14)
	# v1: nu*(rhoA*uA - rhoB*uB)
	movsd	(%rax), %xmm3
	mulsd	8(%rax), %xmm3
	movsd	56(%rax), %xmm4
	mulsd	64(%rax), %xmm4
	subsd	%xmm4, %xmm3
	mulsd	%xmm1, %xmm3
	addsd	8(%r14), %xmm3
	movsd	%xmm3, 8(%r14)
	# v2: nu*(rhoA*vA - rhoB*vB)
	movsd	(%rax), %xmm3
	mulsd	16(%rax), %xmm3
	movsd	56(%rax), %xmm4
	mulsd	72(%rax), %xmm4
	subsd	%xmm4, %xmm3
	mulsd	%xmm1, %xmm3
	addsd	16(%r14), %xmm3
	movsd	%xmm3, 16(%r14)
	# v3: nu*(rhoA*wA - rhoB*wB)
	movsd	(%rax), %xmm3
	mulsd	24(%rax), %xmm3
	movsd	56(%rax), %xmm4
	mulsd	80(%rax), %xmm4
	subsd	%xmm4, %xmm3
	mulsd	%xmm1, %xmm3
	addsd	24(%r14), %xmm3
	movsd	%xmm3, 24(%r14)
	# v4: nu*(EA - EB), E = rho*(u^2+v^2+w^2)/2 + e
	movsd	8(%rax), %xmm3
	mulsd	%xmm3, %xmm3
	movsd	16(%rax), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	movsd	24(%rax), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	mulsd	(%rax), %xmm3
	mulsd	LC_HALF(%rip), %xmm3
	addsd	48(%rax), %xmm3			# EA
	movsd	64(%rax), %xmm5
	mulsd	%xmm5, %xmm5
	movsd	72(%rax), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm5
	movsd	80(%rax), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm5
	mulsd	56(%rax), %xmm5
	mulsd	LC_HALF(%rip), %xmm5
	addsd	104(%rax), %xmm5		# EB
	subsd	%xmm5, %xmm3
	mulsd	%xmm1, %xmm3
	addsd	32(%r14), %xmm3
	movsd	%xmm3, 32(%r14)
.Lnextf:
	add	$128, %rbp
	add	$40, %r14
	add	$56, %rax
	add	$8, %r13
	dec	%rcx
	jnz	.Lface

# ============================== epilogue ====================================
	vzeroupper
	add	%r15, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	ni_faceflux, . - ni_faceflux

	.section .note.GNU-stack,"",@progbits
