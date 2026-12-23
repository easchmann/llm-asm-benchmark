# ===========================================================================
#  ni_faceflux(n, q, shock, hybrid, tiny, smalldens, smallpres, cvisc, flux)
#
#  x86-64 Linux, System V ABI, GNU assembler, AT&T syntax.
#  Uses AVX / AVX2 only (no AVX-512).  No external calls.
#
#  Stack frame (after prologue, %rsp = frame base):
#       +0   hybrid (long)        +8   tiny      +16  smalldens
#       +24  smallpres            +32  cvisc
#       +40  UL[5]  +80 UR[5]  +120 FL[5]  +160 FR[5]      (face temporaries)
#       +232 scratch blocks, one per cell c = j-1, j = 0..n+1 (m = n+2):
#            block j (136 bytes) at SB + 136*j:
#              +0   flattening coefficient (double)
#              +8   right-face state, 8 doubles (vars 0..6 + pad for WENO
#                   4th vector lane)
#              +72  left-face  state, 8 doubles (vars 0..6 + pad)
# ===========================================================================
	.section .rodata
	.align 32
LC_TWO:		.double 2.0, 2.0, 2.0, 2.0
	.align 32
LC_THREE:	.double 3.0, 3.0, 3.0, 3.0
	.align 32
LC_FOUR:	.double 4.0, 4.0, 4.0, 4.0
	.align 32
LC_FIVE:	.double 5.0, 5.0, 5.0, 5.0
	.align 32
LC_SEVEN:	.double 7.0, 7.0, 7.0, 7.0
	.align 32
LC_ELEVEN:	.double 11.0, 11.0, 11.0, 11.0
	.align 32
LC_SIXTH:	.double 0.16666666666666666, 0.16666666666666666
		.double 0.16666666666666666, 0.16666666666666666
	.align 32
LC_T1312:	.double 1.0833333333333333, 1.0833333333333333
		.double 1.0833333333333333, 1.0833333333333333
	.align 32
LC_QUART:	.double 0.25, 0.25, 0.25, 0.25
	.align 32
LC_HALF:	.double 0.5, 0.5, 0.5, 0.5
	.align 32
LC_ONE:		.double 1.0, 1.0, 1.0, 1.0
	.align 32
LC_W1:		.double 0.1, 0.1, 0.1, 0.1
	.align 32
LC_W2:		.double 0.6, 0.6, 0.6, 0.6
	.align 32
LC_W3:		.double 0.3, 0.3, 0.3, 0.3
	.align 32
LC_E36:		.double 1e-36, 1e-36, 1e-36, 1e-36
	.align 32
LC_E99:		.double 1e-99, 1e-99, 1e-99, 1e-99
	.align 32
LC_PT85:	.double 0.85, 0.85, 0.85, 0.85
	.align 32
LC_PT75:	.double 0.75, 0.75, 0.75, 0.75
	.align 32
LC_PT1:		.double 0.1, 0.1, 0.1, 0.1
	.align 32
LC_PT5:		.double 0.5, 0.5, 0.5, 0.5
	.align 32
LC_ABS:		.quad 0x7fffffffffffffff, 0x7fffffffffffffff
		.quad 0x7fffffffffffffff, 0x7fffffffffffffff
	.align 32
LC_ZERO:	.double 0.0, 0.0, 0.0, 0.0

	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function
# ---------------------------------------------------------------------------
# WENOCORE: inputs  %ymm0..%ymm4 = s0..s4 (4 lanes of one variable group)
#           %ymm13 = broadcast flattening coefficient
#           outputs %ymm5 = right-face value, %ymm12 = left-face value
#           (values already mixed, limited; NOT density/pressure clamped)
# ---------------------------------------------------------------------------
.macro WENOCORE
	# ---- smoothness indicators: b1->%ymm8, b2->%ymm9, b3->%ymm10
	vmulpd  LC_TWO(%rip), %ymm1, %ymm5
	vsubpd  %ymm5, %ymm0, %ymm6
	vaddpd  %ymm2, %ymm6, %ymm6
	vmulpd  LC_FOUR(%rip), %ymm1, %ymm5
	vsubpd  %ymm5, %ymm0, %ymm7
	vmulpd  LC_THREE(%rip), %ymm2, %ymm5
	vaddpd  %ymm5, %ymm7, %ymm7
	vmulpd  %ymm6, %ymm6, %ymm6
	vmulpd  %ymm7, %ymm7, %ymm7
	vmulpd  LC_T1312(%rip), %ymm6, %ymm6
	vmulpd  LC_QUART(%rip), %ymm7, %ymm7
	vaddpd  %ymm7, %ymm6, %ymm8
	vmulpd  LC_TWO(%rip), %ymm2, %ymm5
	vsubpd  %ymm5, %ymm1, %ymm6
	vaddpd  %ymm3, %ymm6, %ymm6
	vsubpd  %ymm3, %ymm1, %ymm7
	vmulpd  %ymm6, %ymm6, %ymm6
	vmulpd  %ymm7, %ymm7, %ymm7
	vmulpd  LC_T1312(%rip), %ymm6, %ymm6
	vmulpd  LC_QUART(%rip), %ymm7, %ymm7
	vaddpd  %ymm7, %ymm6, %ymm9
	vmulpd  LC_TWO(%rip), %ymm3, %ymm5
	vsubpd  %ymm5, %ymm2, %ymm6
	vaddpd  %ymm4, %ymm6, %ymm6
	vmulpd  LC_FOUR(%rip), %ymm3, %ymm5
	vmulpd  LC_THREE(%rip), %ymm2, %ymm7
	vsubpd  %ymm5, %ymm7, %ymm7
	vaddpd  %ymm4, %ymm7, %ymm7
	vmulpd  %ymm6, %ymm6, %ymm6
	vmulpd  %ymm7, %ymm7, %ymm7
	vmulpd  LC_T1312(%rip), %ymm6, %ymm6
	vmulpd  LC_QUART(%rip), %ymm7, %ymm7
	vaddpd  %ymm7, %ymm6, %ymm10
	# ---- tau and modified weights c_k = 1 + tau/(b_k + 1e-36)
	vsubpd  %ymm10, %ymm8, %ymm5
	vandpd  LC_ABS(%rip), %ymm5, %ymm5	# tau
	vaddpd  LC_E36(%rip), %ymm8, %ymm6
	vdivpd  %ymm6, %ymm5, %ymm6
	vaddpd  LC_ONE(%rip), %ymm6, %ymm8	# c1
	vaddpd  LC_E36(%rip), %ymm9, %ymm6
	vdivpd  %ymm6, %ymm5, %ymm6
	vaddpd  LC_ONE(%rip), %ymm6, %ymm9	# c2
	vaddpd  LC_E36(%rip), %ymm10, %ymm6
	vdivpd  %ymm6, %ymm5, %ymm6
	vaddpd  LC_ONE(%rip), %ymm6, %ymm10	# c3
	# ---- right-face value
	vmulpd  LC_TWO(%rip), %ymm0, %ymm5
	vmulpd  LC_SEVEN(%rip), %ymm1, %ymm6
	vsubpd  %ymm6, %ymm5, %ymm5
	vmulpd  LC_ELEVEN(%rip), %ymm2, %ymm6
	vaddpd  %ymm6, %ymm5, %ymm5
	vmulpd  LC_SIXTH(%rip), %ymm5, %ymm5	# p1
	vmulpd  LC_FIVE(%rip), %ymm2, %ymm6
	vsubpd  %ymm1, %ymm6, %ymm6
	vmulpd  LC_TWO(%rip), %ymm3, %ymm7
	vaddpd  %ymm7, %ymm6, %ymm6
	vmulpd  LC_SIXTH(%rip), %ymm6, %ymm6	# p2
	vmulpd  LC_TWO(%rip), %ymm2, %ymm7
	vmulpd  LC_FIVE(%rip), %ymm3, %ymm11
	vaddpd  %ymm11, %ymm7, %ymm7
	vsubpd  %ymm4, %ymm7, %ymm7
	vmulpd  LC_SIXTH(%rip), %ymm7, %ymm7	# p3
	vmulpd  %ymm8, %ymm5, %ymm5
	vmulpd  %ymm9, %ymm6, %ymm6
	vmulpd  %ymm10, %ymm7, %ymm7
	vmulpd  LC_W1(%rip), %ymm5, %ymm5
	vmulpd  LC_W2(%rip), %ymm6, %ymm6
	vmulpd  LC_W3(%rip), %ymm7, %ymm7
	vaddpd  %ymm6, %ymm5, %ymm5
	vaddpd  %ymm7, %ymm5, %ymm5		# numerator
	vmulpd  LC_W1(%rip), %ymm8, %ymm6
	vmulpd  LC_W2(%rip), %ymm9, %ymm7
	vaddpd  %ymm7, %ymm6, %ymm6
	vmulpd  LC_W3(%rip), %ymm10, %ymm7
	vaddpd  %ymm7, %ymm6, %ymm6		# denominator
	vdivpd  %ymm6, %ymm5, %ymm5		# right value
	# ---- left-face value
	vmulpd  LC_FIVE(%rip), %ymm1, %ymm6
	vmulpd  LC_TWO(%rip), %ymm2, %ymm7
	vaddpd  %ymm7, %ymm6, %ymm6
	vsubpd  %ymm0, %ymm6, %ymm6
	vmulpd  LC_SIXTH(%rip), %ymm6, %ymm6	# q1
	vmulpd  LC_TWO(%rip), %ymm1, %ymm7
	vmulpd  LC_FIVE(%rip), %ymm2, %ymm11
	vaddpd  %ymm11, %ymm7, %ymm7
	vsubpd  %ymm3, %ymm7, %ymm7
	vmulpd  LC_SIXTH(%rip), %ymm7, %ymm7	# q2
	vmulpd  LC_ELEVEN(%rip), %ymm2, %ymm11
	vmulpd  LC_SEVEN(%rip), %ymm3, %ymm12
	vsubpd  %ymm12, %ymm11, %ymm11
	vmulpd  LC_TWO(%rip), %ymm4, %ymm12
	vaddpd  %ymm12, %ymm11, %ymm11
	vmulpd  LC_SIXTH(%rip), %ymm11, %ymm11	# q3
	vmulpd  %ymm8, %ymm6, %ymm6
	vmulpd  %ymm9, %ymm7, %ymm7
	vmulpd  %ymm10, %ymm11, %ymm11
	vmulpd  LC_W3(%rip), %ymm6, %ymm6
	vmulpd  LC_W2(%rip), %ymm7, %ymm7
	vmulpd  LC_W1(%rip), %ymm11, %ymm11
	vaddpd  %ymm7, %ymm6, %ymm12
	vaddpd  %ymm11, %ymm12, %ymm12		# numerator
	vmulpd  LC_W3(%rip), %ymm8, %ymm6
	vmulpd  LC_W2(%rip), %ymm9, %ymm7
	vaddpd  %ymm7, %ymm6, %ymm6
	vmulpd  LC_W1(%rip), %ymm10, %ymm7
	vaddpd  %ymm7, %ymm6, %ymm6		# denominator
	vdivpd  %ymm6, %ymm12, %ymm12		# left value
	# ---- mix with cell value: coef*value + (1-coef)*s2
	vmulpd  %ymm13, %ymm5, %ymm5
	vmulpd  %ymm13, %ymm12, %ymm12
	vbroadcastsd LC_ONE(%rip), %ymm14
	vsubpd  %ymm13, %ymm14, %ymm7
	vmulpd  %ymm2, %ymm7, %ymm7
	vaddpd  %ymm7, %ymm5, %ymm5
	vaddpd  %ymm7, %ymm12, %ymm12
	# ---- monotonicity: if (valR - s2)*(s2 - valL) <= 0 -> both = s2
	vsubpd  %ymm2, %ymm5, %ymm6
	vsubpd  %ymm12, %ymm2, %ymm7
	vmulpd  %ymm7, %ymm6, %ymm6
	vxorpd  %ymm15, %ymm15, %ymm15
	vcmplepd %ymm15, %ymm6, %ymm14
	vblendvpd %ymm14, %ymm2, %ymm5, %ymm5
	vblendvpd %ymm14, %ymm2, %ymm12, %ymm12
.endm

# ---------------------------------------------------------------------------
ni_faceflux:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r15		# n
	mov	%rsi, %r14		# q
	mov	%rdx, %r13		# shock
	mov	%r8,  %r12		# flux

	lea	2(%rdi), %rax		# m = n+2
	imul	$136, %rax, %rax	# scratch size
	add	$15, %rax
	and	$-16, %rax
	add	$232, %rax		# + header (frame size stays 8 mod 16)
	mov	%rax, %rbx		# remember frame size for epilogue
	sub	%rax, %rsp

	mov	%rcx, (%rsp)		# hybrid
	vmovsd	%xmm0, 8(%rsp)		# tiny
	vmovsd	%xmm1, 16(%rsp)		# smalldens
	vmovsd	%xmm2, 24(%rsp)		# smallpres
	vmovsd	%xmm3, 32(%rsp)		# cvisc

# ============================== step 1: flattening ==========================
	mov	%r15, %rcx
	add	$2, %rcx		# m cells: c = -1 .. n
	lea	232(%rsp), %rbp		# SB (block of cell c = -1)
	lea	112(%r14), %rdx		# q base (cells' var0) of cell c = -1
.Lflatten:
	vmovsd	88(%rdx), %xmm0		# p(c+1)
	vsubsd	-24(%rdx), %xmm0, %xmm0	# p(c+1) - p(c-1)
	vandpd	LC_ABS(%rip), %xmm0, %xmm0
	vmovapd	%xmm0, %xmm3		# d
	vmovsd	40(%rdx), %xmm1		# gamma(c)
	vmulsd	32(%rdx), %xmm1, %xmm1	# gamma*p(c)
	vdivsd	%xmm1, %xmm3, %xmm3	# z
	vmovsd	144(%rdx), %xmm1	# p(c+2)
	vsubsd	-80(%rdx), %xmm1, %xmm1	# p(c+2) - p(c-2)
	vandpd	LC_ABS(%rip), %xmm1, %xmm1
	vmaxsd	LC_E99(%rip), %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm0	# b
	vmovsd	64(%rdx), %xmm1		# u(c+1)
	vucomisd 8(%rdx), %xmm1		# u(c+1) < u(c) ?
	jb	.Lfl_lo
	vmovsd	LC_ONE(%rip), %xmm0
	jmp	.Lfl_st
.Lfl_lo:
	vmovsd	LC_PT85(%rip), %xmm2
	vsubsd	%xmm0, %xmm2, %xmm2	# (0.85 - b)
	vdivsd	LC_PT1(%rip), %xmm2, %xmm2
	vmaxsd	LC_ZERO(%rip), %xmm2, %xmm2
	vminsd	LC_ONE(%rip), %xmm2, %xmm2
	vmovsd	LC_PT75(%rip), %xmm4
	vsubsd	%xmm3, %xmm4, %xmm4	# (0.75 - z)
	vdivsd	LC_PT5(%rip), %xmm4, %xmm4
	vminsd	LC_ONE(%rip), %xmm4, %xmm4
	vmaxsd	%xmm4, %xmm2, %xmm2
	vmovapd	%xmm2, %xmm0
.Lfl_st:
	vmovsd	%xmm0, (%rbp)
	add	$136, %rbp
	add	$56, %rdx
	dec	%rcx
	jnz	.Lflatten

# ============================ step 2: reconstruction ========================
	mov	%r15, %rcx
	add	$2, %rcx
	lea	232(%rsp), %rbp		# SB
	lea	112(%r14), %rsi		# q cell base of c = -1
.Lrecon:
	# ---- group A: variables 0..3 (rho,u,v,w)
	vmovupd -112(%rsi), %ymm0	# s0
	vmovupd -56(%rsi), %ymm1	# s1
	vmovupd (%rsi), %ymm2		# s2
	vmovupd 56(%rsi), %ymm3	# s3
	vmovupd 112(%rsi), %ymm4	# s4
	vmovsd	(%rbp), %xmm15		# flattening coefficient
	vbroadcastsd %xmm15, %ymm13
	WENOCORE
	vmovupd %ymm5, 8(%rbp)		# right-face state, vars 0..3
	vmovupd %ymm12, 72(%rbp)	# left-face  state, vars 0..3
	# ---- group B: variables 4..6 (p,gamma,e); 4th lane = scratch, stored
	#      into the per-state pad slot
	vmovupd -80(%rsi), %xmm15	# (p,gamma) of c-2
	vmovsd	-64(%rsi), %xmm14	# e of c-2
	vbroadcastsd %xmm14, %ymm0
	vinsertf128 $0, %xmm15, %ymm0, %ymm0
	vmovupd -24(%rsi), %xmm15
	vmovsd	-8(%rsi), %xmm14
	vbroadcastsd %xmm14, %ymm1
	vinsertf128 $0, %xmm15, %ymm1, %ymm1
	vmovupd 32(%rsi), %xmm15
	vmovsd	48(%rsi), %xmm14
	vbroadcastsd %xmm14, %ymm2
	vinsertf128 $0, %xmm15, %ymm2, %ymm2
	vmovupd 88(%rsi), %xmm15
	vmovsd	104(%rsi), %xmm14
	vbroadcastsd %xmm14, %ymm3
	vinsertf128 $0, %xmm15, %ymm3, %ymm3
	vmovupd 144(%rsi), %xmm15
	vmovsd	160(%rsi), %xmm14
	vbroadcastsd %xmm14, %ymm4
	vinsertf128 $0, %xmm15, %ymm4, %ymm4
	vmovsd	(%rbp), %xmm15
	vbroadcastsd %xmm15, %ymm13
	WENOCORE
	vmovupd %ymm5, 40(%rbp)		# right-face state, vars 4..7 (7 = pad)
	vmovupd %ymm12, 104(%rbp)	# left-face  state, vars 4..7
	# ---- floor density and pressure of both face states
	vmovsd	8(%rbp), %xmm0
	vmaxsd	16(%rsp), %xmm0, %xmm0
	vmovsd	%xmm0, 8(%rbp)
	vmovsd	72(%rbp), %xmm0
	vmaxsd	16(%rsp), %xmm0, %xmm0
	vmovsd	%xmm0, 72(%rbp)
	vmovsd	40(%rbp), %xmm0
	vmaxsd	24(%rsp), %xmm0, %xmm0
	vmovsd	%xmm0, 40(%rbp)
	vmovsd	104(%rbp), %xmm0
	vmaxsd	24(%rsp), %xmm0, %xmm0
	vmovsd	%xmm0, 104(%rbp)
	add	$136, %rbp
	add	$56, %rsi
	dec	%rcx
	jnz	.Lrecon

# ========================= step 3 + 4: faces ================================
	mov	%r15, %rcx
	inc	%rcx			# n+1 faces
	lea	240(%rsp), %rbp		# left face state (cell f-1 rstate) of f=0
	lea	112(%r14), %rax		# q cell base of cell f-1 (for viscosity)
.Lface:
	# --- if min(rhoL,rhoR,pL,pR) < tiny -> zero flux
	vmovsd	(%rbp), %xmm0
	vminsd	200(%rbp), %xmm0, %xmm0
	vminsd	32(%rbp), %xmm0, %xmm0
	vminsd	232(%rbp), %xmm0, %xmm0
	vucomisd 8(%rsp), %xmm0
	jb	.Lzflux
	lea	200(%rbp), %rdx		# right face state base
	# --- conserved + physical flux, left side
	vmovsd	(%rbp), %xmm0		# rhoL
	vmovsd	8(%rbp), %xmm1		# uL
	vmovsd	%xmm0, 40(%rsp)		# UL0
	vmulsd	%xmm1, %xmm0, %xmm7
	vmovsd	%xmm7, 48(%rsp)		# UL1
	vmulsd	16(%rbp), %xmm0, %xmm7
	vmovsd	%xmm7, 56(%rsp)		# UL2
	vmulsd	24(%rbp), %xmm0, %xmm7
	vmovsd	%xmm7, 64(%rsp)		# UL3
	vmulsd	%xmm1, %xmm1, %xmm7
	vmovsd	16(%rbp), %xmm2
	vmulsd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm7, %xmm7
	vmovsd	24(%rbp), %xmm2
	vmulsd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm7, %xmm7
	vmulsd	%xmm0, %xmm7, %xmm7
	vmulsd	LC_HALF(%rip), %xmm7, %xmm7
	vaddsd	48(%rbp), %xmm7, %xmm7
	vmovsd	%xmm7, 72(%rsp)		# UL4
	vmovsd	48(%rsp), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, 120(%rsp)	# FL0
	vaddsd	32(%rbp), %xmm3, %xmm3
	vmovsd	%xmm3, 128(%rsp)	# FL1
	vmovsd	56(%rsp), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, 136(%rsp)	# FL2
	vmovsd	64(%rsp), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, 144(%rsp)	# FL3
	vmovsd	72(%rsp), %xmm3
	vaddsd	32(%rbp), %xmm3, %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, 152(%rsp)	# FL4
	# --- conserved + physical flux, right side
	vmovsd	(%rdx), %xmm0		# rhoR
	vmovsd	8(%rdx), %xmm1		# uR
	vmovsd	%xmm0, 80(%rsp)		# UR0
	vmulsd	%xmm1, %xmm0, %xmm5
	vmovsd	%xmm5, 88(%rsp)		# UR1
	vmulsd	16(%rdx), %xmm0, %xmm5
	vmovsd	%xmm5, 96(%rsp)		# UR2
	vmulsd	24(%rdx), %xmm0, %xmm5
	vmovsd	%xmm5, 104(%rsp)	# UR3
	vmulsd	%xmm1, %xmm1, %xmm5
	vmovsd	16(%rdx), %xmm6
	vmulsd	%xmm6, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmovsd	24(%rdx), %xmm6
	vmulsd	%xmm6, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmulsd	%xmm0, %xmm5, %xmm5
	vmulsd	LC_HALF(%rip), %xmm5, %xmm5
	vaddsd	48(%rdx), %xmm5, %xmm5
	vmovsd	%xmm5, 112(%rsp)	# UR4
	vmovsd	88(%rsp), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, 160(%rsp)	# FR0
	vaddsd	32(%rdx), %xmm3, %xmm3
	vmovsd	%xmm3, 168(%rsp)	# FR1
	vmovsd	96(%rsp), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, 176(%rsp)	# FR2
	vmovsd	104(%rsp), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, 184(%rsp)	# FR3
	vmovsd	112(%rsp), %xmm3
	vaddsd	32(%rdx), %xmm3, %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, 192(%rsp)	# FR4
	# --- Davis wave speeds
	vmovsd	40(%rbp), %xmm0		# gammaL
	vmulsd	32(%rbp), %xmm0, %xmm0
	vdivsd	(%rbp), %xmm0, %xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm0	# cL
	vmovsd	40(%rdx), %xmm1		# gammaR
	vmulsd	32(%rdx), %xmm1, %xmm1
	vdivsd	(%rdx), %xmm1, %xmm1
	vsqrtsd	%xmm1, %xmm1, %xmm1	# cR
	vmovsd	8(%rbp), %xmm2
	vsubsd	%xmm0, %xmm2, %xmm2	# uL - cL
	vmovsd	8(%rdx), %xmm3
	vsubsd	%xmm1, %xmm3, %xmm3	# uR - cR
	vminsd	%xmm3, %xmm2, %xmm2	# SL
	vmovsd	8(%rbp), %xmm3
	vaddsd	%xmm0, %xmm3, %xmm3	# uL + cL
	vmovsd	8(%rdx), %xmm6
	vaddsd	%xmm1, %xmm6, %xmm6	# uR + cR
	vmaxsd	%xmm6, %xmm3, %xmm4	# SR
	# --- solver selection
	mov	(%rsp), %rsi		# hybrid
	test	%rsi, %rsi
	jnz	.Lhyb
.Lexact:
	vxorpd	%xmm0, %xmm0, %xmm0
	vucomisd %xmm0, %xmm2		# SL >= 0 -> FL
	jae	.Lleft
	vucomisd %xmm0, %xmm4		# SR < 0 -> FR
	jb	.Lright
	jmp	.Lstar
.Lhyb:
	mov	(%r13), %rsi		# shock flag of cell f-1
	or	8(%r13), %rsi		# shock flag of cell f
	jz	.Lexact
.Lhll:
	vxorpd	%xmm0, %xmm0, %xmm0
	vucomisd %xmm0, %xmm2		# SL > 0 -> FL
	ja	.Lleft
	vucomisd %xmm0, %xmm4		# SR < 0 -> FR
	jb	.Lright
	# HLL: (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL)
	vmulsd	%xmm2, %xmm4, %xmm5	# SR*SL
	vsubsd	%xmm2, %xmm4, %xmm6	# SR-SL
	vmovsd	80(%rsp), %xmm0
	vsubsd	40(%rsp), %xmm0, %xmm0
	vmulsd	%xmm5, %xmm0, %xmm0
	vmovsd	120(%rsp), %xmm1
	vmulsd	%xmm4, %xmm1, %xmm1
	vmovsd	160(%rsp), %xmm7
	vmulsd	%xmm2, %xmm7, %xmm7
	vsubsd	%xmm7, %xmm1, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vdivsd	%xmm6, %xmm1, %xmm1
	vmovsd	%xmm1, (%r12)
	vmovsd	88(%rsp), %xmm0
	vsubsd	48(%rsp), %xmm0, %xmm0
	vmulsd	%xmm5, %xmm0, %xmm0
	vmovsd	128(%rsp), %xmm1
	vmulsd	%xmm4, %xmm1, %xmm1
	vmovsd	168(%rsp), %xmm7
	vmulsd	%xmm2, %xmm7, %xmm7
	vsubsd	%xmm7, %xmm1, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vdivsd	%xmm6, %xmm1, %xmm1
	vmovsd	%xmm1, 8(%r12)
	vmovsd	96(%rsp), %xmm0
	vsubsd	56(%rsp), %xmm0, %xmm0
	vmulsd	%xmm5, %xmm0, %xmm0
	vmovsd	136(%rsp), %xmm1
	vmulsd	%xmm4, %xmm1, %xmm1
	vmovsd	176(%rsp), %xmm7
	vmulsd	%xmm2, %xmm7, %xmm7
	vsubsd	%xmm7, %xmm1, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vdivsd	%xmm6, %xmm1, %xmm1
	vmovsd	%xmm1, 16(%r12)
	vmovsd	104(%rsp), %xmm0
	vsubsd	64(%rsp), %xmm0, %xmm0
	vmulsd	%xmm5, %xmm0, %xmm0
	vmovsd	144(%rsp), %xmm1
	vmulsd	%xmm4, %xmm1, %xmm1
	vmovsd	184(%rsp), %xmm7
	vmulsd	%xmm2, %xmm7, %xmm7
	vsubsd	%xmm7, %xmm1, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vdivsd	%xmm6, %xmm1, %xmm1
	vmovsd	%xmm1, 24(%r12)
	vmovsd	112(%rsp), %xmm0
	vsubsd	72(%rsp), %xmm0, %xmm0
	vmulsd	%xmm5, %xmm0, %xmm0
	vmovsd	152(%rsp), %xmm1
	vmulsd	%xmm4, %xmm1, %xmm1
	vmovsd	192(%rsp), %xmm7
	vmulsd	%xmm2, %xmm7, %xmm7
	vsubsd	%xmm7, %xmm1, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vdivsd	%xmm6, %xmm1, %xmm1
	vmovsd	%xmm1, 32(%r12)
	jmp	.Lvisc
.Lleft:
	vmovups 120(%rsp), %xmm0
	vmovups %xmm0, (%r12)
	vmovups 136(%rsp), %xmm0
	vmovups %xmm0, 16(%r12)
	vmovsd	152(%rsp), %xmm0
	vmovsd	%xmm0, 32(%r12)
	jmp	.Lvisc
.Lright:
	vmovups 160(%rsp), %xmm0
	vmovups %xmm0, (%r12)
	vmovups 176(%rsp), %xmm0
	vmovups %xmm0, 16(%r12)
	vmovsd	192(%rsp), %xmm0
	vmovsd	%xmm0, 32(%r12)
	jmp	.Lvisc
.Lzflux:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovups %xmm0, (%r12)
	vmovups %xmm0, 16(%r12)
	vmovsd	%xmm0, 32(%r12)
	jmp	.Lvisc
.Lstar:
	# mL = rhoL*(SL-uL),  mR = rhoR*(SR-uR)
	vsubsd	8(%rbp), %xmm2, %xmm5
	vmulsd	(%rbp), %xmm5, %xmm5	# mL
	vsubsd	8(%rdx), %xmm4, %xmm6
	vmulsd	(%rdx), %xmm6, %xmm6	# mR
	# qs = (mR*uR - mL*uL + pL - pR)/(mR - mL)
	vmulsd	8(%rdx), %xmm6, %xmm7
	vmulsd	8(%rbp), %xmm5, %xmm3
	vsubsd	%xmm3, %xmm7, %xmm7
	vaddsd	32(%rbp), %xmm7, %xmm7
	vsubsd	32(%rdx), %xmm7, %xmm7
	vsubsd	%xmm5, %xmm6, %xmm3
	vdivsd	%xmm3, %xmm7, %xmm7	# qs
	# ps = mL*(qs-uL) + pL
	vsubsd	8(%rbp), %xmm7, %xmm3
	vmulsd	%xmm5, %xmm3, %xmm3
	vaddsd	32(%rbp), %xmm3, %xmm3	# ps
	# choose the side
	vxorpd	%xmm5, %xmm5, %xmm5
	vucomisd %xmm5, %xmm7		# qs >= 0 ?
	jae	.LpkL
	lea	(%rdx), %rsi		# right side state
	lea	80(%rsp), %r10		# UR
	lea	160(%rsp), %r11		# FR
	vmovapd	%xmm4, %xmm2		# S = SR
	jmp	.Lst2
.LpkL:
	mov	%rbp, %rsi		# left side state
	lea	40(%rsp), %r10		# UL
	lea	120(%rsp), %r11		# FL
.Lst2:
	# k = S - u, d = S - qs
	vsubsd	8(%rsi), %xmm2, %xmm0	# k
	vmovapd	%xmm2, %xmm1
	vsubsd	%xmm7, %xmm1, %xmm1	# d
	# star0 = rho*k/d ; flux = F + S*(star - U)
	vmulsd	(%rsi), %xmm0, %xmm5
	vdivsd	%xmm1, %xmm5, %xmm5
	vmulsd	%xmm2, %xmm5, %xmm6
	vsubsd	(%r10), %xmm6, %xmm6
	vaddsd	(%r11), %xmm6, %xmm6
	vmovsd	%xmm6, (%r12)
	# star1 = star0*qs
	vmulsd	%xmm7, %xmm5, %xmm5
	vmulsd	%xmm2, %xmm5, %xmm6
	vsubsd	8(%r10), %xmm6, %xmm6
	vaddsd	8(%r11), %xmm6, %xmm6
	vmovsd	%xmm6, 8(%r12)
	# star2 = rho*v*k/d
	vmulsd	(%rsi), %xmm0, %xmm5
	vmulsd	16(%rsi), %xmm5, %xmm5
	vdivsd	%xmm1, %xmm5, %xmm5
	vmulsd	%xmm2, %xmm5, %xmm6
	vsubsd	16(%r10), %xmm6, %xmm6
	vaddsd	16(%r11), %xmm6, %xmm6
	vmovsd	%xmm6, 16(%r12)
	# star3 = rho*w*k/d
	vmulsd	(%rsi), %xmm0, %xmm5
	vmulsd	24(%rsi), %xmm5, %xmm5
	vdivsd	%xmm1, %xmm5, %xmm5
	vmulsd	%xmm2, %xmm5, %xmm6
	vsubsd	24(%r10), %xmm6, %xmm6
	vaddsd	24(%r11), %xmm6, %xmm6
	vmovsd	%xmm6, 24(%r12)
	# star4 = (E*k + ps*qs - p*u)/d
	vmovsd	32(%r10), %xmm5		# E
	vmulsd	%xmm0, %xmm5, %xmm5
	vmulsd	%xmm7, %xmm3, %xmm6	# ps*qs
	vaddsd	%xmm6, %xmm5, %xmm5
	vmovsd	32(%rsi), %xmm6		# p
	vmulsd	8(%rsi), %xmm6, %xmm6	# p*u
	vsubsd	%xmm6, %xmm5, %xmm5
	vdivsd	%xmm1, %xmm5, %xmm5
	vmulsd	%xmm2, %xmm5, %xmm6
	vsubsd	32(%r10), %xmm6, %xmm6
	vaddsd	32(%r11), %xmm6, %xmm6
	vmovsd	%xmm6, 32(%r12)
	# ================= step 4: artificial viscosity =========================
.Lvisc:
	vmovsd	32(%rsp), %xmm0		# cvisc
	vxorpd	%xmm1, %xmm1, %xmm1
	vucomisd %xmm1, %xmm0
	je	.Lnextf
	# nu = cvisc * max(uA - uB, 0)   (A = cell f-1, B = cell f)
	vmovsd	8(%rax), %xmm1		# uA
	vsubsd	64(%rax), %xmm1, %xmm1	# uA - uB
	vxorpd	%xmm2, %xmm2, %xmm2
	vmaxsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1	# nu
	# v0: rhoA - rhoB
	vmovsd	(%rax), %xmm3
	vsubsd	56(%rax), %xmm3, %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	(%r12), %xmm3, %xmm3
	vmovsd	%xmm3, (%r12)
	# v1: rhoA*uA - rhoB*uB
	vmovsd	(%rax), %xmm3
	vmulsd	8(%rax), %xmm3, %xmm3
	vmovsd	56(%rax), %xmm4
	vmulsd	64(%rax), %xmm4, %xmm4
	vsubsd	%xmm4, %xmm3, %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	8(%r12), %xmm3, %xmm3
	vmovsd	%xmm3, 8(%r12)
	# v2: rhoA*vA - rhoB*vB
	vmovsd	(%rax), %xmm3
	vmulsd	16(%rax), %xmm3, %xmm3
	vmovsd	56(%rax), %xmm4
	vmulsd	72(%rax), %xmm4, %xmm4
	vsubsd	%xmm4, %xmm3, %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	16(%r12), %xmm3, %xmm3
	vmovsd	%xmm3, 16(%r12)
	# v3: rhoA*wA - rhoB*wB
	vmovsd	(%rax), %xmm3
	vmulsd	24(%rax), %xmm3, %xmm3
	vmovsd	56(%rax), %xmm4
	vmulsd	80(%rax), %xmm4, %xmm4
	vsubsd	%xmm4, %xmm3, %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	24(%r12), %xmm3, %xmm3
	vmovsd	%xmm3, 24(%r12)
	# v4: rhoA*(uA^2+vA^2+wA^2)/2 + eA  -  (same for B)
	vmovsd	8(%rax), %xmm3
	vmulsd	%xmm3, %xmm3, %xmm3
	vmovsd	16(%rax), %xmm4
	vmulsd	%xmm4, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	24(%rax), %xmm4
	vmulsd	%xmm4, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmulsd	(%rax), %xmm3, %xmm3
	vmulsd	LC_HALF(%rip), %xmm3, %xmm3
	vaddsd	48(%rax), %xmm3, %xmm3	# EA
	vmovsd	64(%rax), %xmm5
	vmulsd	%xmm5, %xmm5, %xmm5
	vmovsd	72(%rax), %xmm4
	vmulsd	%xmm4, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	80(%rax), %xmm4
	vmulsd	%xmm4, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm5, %xmm5
	vmulsd	56(%rax), %xmm5, %xmm5
	vmulsd	LC_HALF(%rip), %xmm5, %xmm5
	vaddsd	104(%rax), %xmm5, %xmm5	# EB
	vsubsd	%xmm5, %xmm3, %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	32(%r12), %xmm3, %xmm3
	vmovsd	%xmm3, 32(%r12)
.Lnextf:
	add	$136, %rbp
	add	$40, %r12
	add	$56, %rax
	add	$8, %r13
	dec	%rcx
	jnz	.Lface

# ============================== epilogue ====================================
	vzeroupper
	add	%rbx, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	ni_faceflux, . - ni_faceflux

	.section .note.GNU-stack,"",@progbits
