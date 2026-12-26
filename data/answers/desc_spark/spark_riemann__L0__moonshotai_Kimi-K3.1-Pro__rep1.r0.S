	.text
	.globl	spark_riemann
	.type	spark_riemann, @function
spark_riemann:
	subq	$256, %rsp

	# Keep tiny in xmm15.  rsi becomes the current R pointer, and
	# rdi is the number of faces remaining.
	movsd	%xmm0, %xmm15
	leaq	1(%rdi), %rdi
	leaq	56(%rsi), %rsi

.Lface_loop:
	# Near-vacuum test.  The explicit positive test also prevents an
	# unordered comparison from being mistaken for a less-than result.
	pxor	%xmm2, %xmm2

	movsd	0(%rdx), %xmm1		# rL
	ucomisd	%xmm2, %xmm1
	jbe	.Lcheck_rr
	ucomisd	%xmm15, %xmm1
	jb	.Lzero_flux

.Lcheck_rr:
	movsd	0(%rsi), %xmm1		# rR
	ucomisd	%xmm2, %xmm1
	jbe	.Lcheck_pl
	ucomisd	%xmm15, %xmm1
	jb	.Lzero_flux

.Lcheck_pl:
	movsd	32(%rdx), %xmm1		# pL
	ucomisd	%xmm2, %xmm1
	jbe	.Lcheck_pr
	ucomisd	%xmm15, %xmm1
	jb	.Lzero_flux

.Lcheck_pr:
	movsd	32(%rsi), %xmm1		# pR
	ucomisd	%xmm2, %xmm1
	jbe	.Lstates_ok
	ucomisd	%xmm15, %xmm1
	jb	.Lzero_flux

.Lstates_ok:
	# cL and the two left-hand wave-speed candidates.
	movsd	40(%rdx), %xmm0
	mulsd	32(%rdx), %xmm0
	divsd	0(%rdx), %xmm0
	sqrtsd	%xmm0, %xmm0		# cL

	movsd	8(%rdx), %xmm1
	subsd	%xmm0, %xmm1		# uL - cL
	movsd	8(%rdx), %xmm2
	addsd	%xmm0, %xmm2		# uL + cL

	# cR and the right-hand candidates.
	movsd	40(%rsi), %xmm3
	mulsd	32(%rsi), %xmm3
	divsd	0(%rsi), %xmm3
	sqrtsd	%xmm3, %xmm3		# cR

	movsd	8(%rsi), %xmm4
	subsd	%xmm3, %xmm4		# uR - cR
	minsd	%xmm4, %xmm1
	movapd	%xmm1, %xmm14		# SL

	movsd	8(%rsi), %xmm4
	addsd	%xmm3, %xmm4		# uR + cR
	maxsd	%xmm4, %xmm2
	movapd	%xmm2, %xmm13		# SR

	# UL at stack offsets 0..32.
	movsd	0(%rdx), %xmm5		# rL
	movsd	%xmm5, 0(%rsp)

	movapd	%xmm5, %xmm0
	mulsd	8(%rdx), %xmm0
	movsd	%xmm0, 8(%rsp)

	movapd	%xmm5, %xmm0
	mulsd	16(%rdx), %xmm0
	movsd	%xmm0, 16(%rsp)

	movapd	%xmm5, %xmm0
	mulsd	24(%rdx), %xmm0
	movsd	%xmm0, 24(%rsp)

	movsd	8(%rdx), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	16(%rdx), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	24(%rdx), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0		# u2L

	movsd	.Lhalf(%rip), %xmm1
	mulsd	%xmm5, %xmm1
	mulsd	%xmm0, %xmm1
	addsd	48(%rdx), %xmm1
	movsd	%xmm1, 32(%rsp)		# UL[4]

	# UR at stack offsets 40..72.
	movsd	0(%rsi), %xmm5		# rR
	movsd	%xmm5, 40(%rsp)

	movapd	%xmm5, %xmm0
	mulsd	8(%rsi), %xmm0
	movsd	%xmm0, 48(%rsp)

	movapd	%xmm5, %xmm0
	mulsd	16(%rsi), %xmm0
	movsd	%xmm0, 56(%rsp)

	movapd	%xmm5, %xmm0
	mulsd	24(%rsi), %xmm0
	movsd	%xmm0, 64(%rsp)

	movsd	8(%rsi), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	16(%rsi), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	24(%rsi), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0		# u2R

	movsd	.Lhalf(%rip), %xmm1
	mulsd	%xmm5, %xmm1
	mulsd	%xmm0, %xmm1
	addsd	48(%rsi), %xmm1
	movsd	%xmm1, 72(%rsp)		# UR[4]

	# FL at stack offsets 80..112.
	movsd	0(%rdx), %xmm0
	mulsd	8(%rdx), %xmm0		# rL*uL
	movsd	%xmm0, 80(%rsp)

	movapd	%xmm0, %xmm1
	mulsd	8(%rdx), %xmm1
	addsd	32(%rdx), %xmm1
	movsd	%xmm1, 88(%rsp)

	movapd	%xmm0, %xmm1
	mulsd	16(%rdx), %xmm1
	movsd	%xmm1, 96(%rsp)

	movapd	%xmm0, %xmm1
	mulsd	24(%rdx), %xmm1
	movsd	%xmm1, 104(%rsp)

	movsd	32(%rsp), %xmm1
	addsd	32(%rdx), %xmm1
	mulsd	8(%rdx), %xmm1
	movsd	%xmm1, 112(%rsp)

	# FR at stack offsets 120..152.
	movsd	0(%rsi), %xmm0
	mulsd	8(%rsi), %xmm0		# rR*uR
	movsd	%xmm0, 120(%rsp)

	movapd	%xmm0, %xmm1
	mulsd	8(%rsi), %xmm1
	addsd	32(%rsi), %xmm1
	movsd	%xmm1, 128(%rsp)

	movapd	%xmm0, %xmm1
	mulsd	16(%rsi), %xmm1
	movsd	%xmm1, 136(%rsp)

	movapd	%xmm0, %xmm1
	mulsd	24(%rsi), %xmm1
	movsd	%xmm1, 144(%rsp)

	movsd	72(%rsp), %xmm1
	addsd	32(%rsi), %xmm1
	mulsd	8(%rsi), %xmm1
	movsd	%xmm1, 152(%rsp)

	# Select HLL only in hybrid mode next to a flagged shock.
	testq	%r8, %r8
	jz	.Lnormal_hllc
	movq	0(%rcx), %rax
	orq	8(%rcx), %rax
	jz	.Lnormal_hllc

	pxor	%xmm0, %xmm0
	ucomisd	%xmm0, %xmm14		# SL > 0?
	ja	.Lcopy_fl
	ucomisd	%xmm13, %xmm0		# 0 > SR?
	ja	.Lcopy_fr

	# HLL flux.  xmm5 = SR-SL and xmm6 = SR*SL.
	movapd	%xmm13, %xmm5
	subsd	%xmm14, %xmm5
	movapd	%xmm13, %xmm6
	mulsd	%xmm14, %xmm6

	xorl	%eax, %eax
.Lhll_loop:
	movapd	%xmm13, %xmm0
	mulsd	80(%rsp,%rax,1), %xmm0	# SR*FL[v]

	movapd	%xmm14, %xmm1
	mulsd	120(%rsp,%rax,1), %xmm1	# SL*FR[v]
	subsd	%xmm1, %xmm0

	movapd	%xmm6, %xmm1
	movsd	40(%rsp,%rax,1), %xmm2
	subsd	0(%rsp,%rax,1), %xmm2	# UR[v]-UL[v]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm5, %xmm0
	movsd	%xmm0, 0(%r9,%rax,1)

	addq	$8, %rax
	cmpq	$40, %rax
	jb	.Lhll_loop
	jmp	.Lnext_face

.Lnormal_hllc:
	pxor	%xmm0, %xmm0
	ucomisd	%xmm0, %xmm14		# SL >= 0?
	jae	.Lcopy_fl

	# Star-region contact speed qs.
	movsd	0(%rsi), %xmm0
	mulsd	8(%rsi), %xmm0		# rR*uR
	movapd	%xmm13, %xmm1
	subsd	8(%rsi), %xmm1		# SR-uR
	mulsd	%xmm1, %xmm0

	movsd	0(%rdx), %xmm2
	mulsd	8(%rdx), %xmm2		# rL*uL
	movapd	%xmm14, %xmm3
	subsd	8(%rdx), %xmm3		# SL-uL
	mulsd	%xmm3, %xmm2

	subsd	%xmm2, %xmm0
	addsd	32(%rdx), %xmm0
	subsd	32(%rsi), %xmm0		# numerator

	movsd	0(%rsi), %xmm2
	movapd	%xmm13, %xmm3
	subsd	8(%rsi), %xmm3
	mulsd	%xmm3, %xmm2		# rR*(SR-uR)

	movsd	0(%rdx), %xmm3
	movapd	%xmm14, %xmm4
	subsd	8(%rdx), %xmm4
	mulsd	%xmm4, %xmm3		# rL*(SL-uL)

	subsd	%xmm3, %xmm2
	divsd	%xmm2, %xmm0
	movapd	%xmm0, %xmm12		# qs

	# nL, dL, nR, dR.
	movapd	%xmm14, %xmm10
	subsd	8(%rdx), %xmm10		# nL = SL-uL
	movapd	%xmm14, %xmm9
	subsd	%xmm12, %xmm9		# dL = SL-qs

	movapd	%xmm13, %xmm8
	subsd	8(%rsi), %xmm8		# nR = SR-uR
	movapd	%xmm13, %xmm7
	subsd	%xmm12, %xmm7		# dR = SR-qs

	# ps = rL*nL*(qs-uL)+pL.
	movsd	0(%rdx), %xmm0
	mulsd	%xmm10, %xmm0
	movapd	%xmm12, %xmm1
	subsd	8(%rdx), %xmm1
	mulsd	%xmm1, %xmm0
	addsd	32(%rdx), %xmm0
	movapd	%xmm0, %xmm11		# ps

	pxor	%xmm0, %xmm0
	ucomisd	%xmm0, %xmm12		# qs >= 0?
	jae	.Lstar_left

	ucomisd	%xmm0, %xmm13		# SR >= 0?
	jae	.Lstar_right
	jmp	.Lcopy_fr

.Lstar_left:
	movapd	%xmm14, %xmm6		# S = SL

	# US at stack offsets 160..192.
	movsd	0(%rsp), %xmm0
	mulsd	%xmm10, %xmm0
	divsd	%xmm9, %xmm0
	movsd	%xmm0, 160(%rsp)	# US[0]

	movapd	%xmm0, %xmm1
	mulsd	%xmm12, %xmm1
	movsd	%xmm1, 168(%rsp)	# US[1] = US[0]*qs

	movsd	16(%rsp), %xmm0
	mulsd	%xmm10, %xmm0
	divsd	%xmm9, %xmm0
	movsd	%xmm0, 176(%rsp)

	movsd	24(%rsp), %xmm0
	mulsd	%xmm10, %xmm0
	divsd	%xmm9, %xmm0
	movsd	%xmm0, 184(%rsp)

	movsd	32(%rsp), %xmm0
	mulsd	%xmm10, %xmm0
	divsd	%xmm9, %xmm0		# UL[4]*nL/dL

	movapd	%xmm11, %xmm1
	mulsd	%xmm12, %xmm1		# ps*qs
	movsd	32(%rdx), %xmm2
	mulsd	8(%rdx), %xmm2		# pL*uL
	subsd	%xmm2, %xmm1
	divsd	%xmm9, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, 192(%rsp)

	# F[v] = FL[v] + SL*(US[v]-UL[v]).
	xorl	%eax, %eax
.Lstar_left_flux_loop:
	movsd	80(%rsp,%rax,1), %xmm0
	movsd	160(%rsp,%rax,1), %xmm1
	subsd	0(%rsp,%rax,1), %xmm1
	mulsd	%xmm6, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, 0(%r9,%rax,1)
	addq	$8, %rax
	cmpq	$40, %rax
	jb	.Lstar_left_flux_loop
	jmp	.Lnext_face

.Lstar_right:
	movapd	%xmm13, %xmm6		# S = SR

	movsd	40(%rsp), %xmm0
	mulsd	%xmm8, %xmm0
	divsd	%xmm7, %xmm0
	movsd	%xmm0, 160(%rsp)	# US[0]

	movapd	%xmm0, %xmm1
	mulsd	%xmm12, %xmm1
	movsd	%xmm1, 168(%rsp)	# US[1] = US[0]*qs

	movsd	56(%rsp), %xmm0
	mulsd	%xmm8, %xmm0
	divsd	%xmm7, %xmm0
	movsd	%xmm0, 176(%rsp)

	movsd	64(%rsp), %xmm0
	mulsd	%xmm8, %xmm0
	divsd	%xmm7, %xmm0
	movsd	%xmm0, 184(%rsp)

	movsd	72(%rsp), %xmm0
	mulsd	%xmm8, %xmm0
	divsd	%xmm7, %xmm0		# UR[4]*nR/dR

	movapd	%xmm11, %xmm1
	mulsd	%xmm12, %xmm1		# ps*qs
	movsd	32(%rsi), %xmm2
	mulsd	8(%rsi), %xmm2		# pR*uR
	subsd	%xmm2, %xmm1
	divsd	%xmm7, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, 192(%rsp)

	# F[v] = FR[v] + SR*(US[v]-UR[v]).
	xorl	%eax, %eax
.Lstar_right_flux_loop:
	movsd	120(%rsp,%rax,1), %xmm0
	movsd	160(%rsp,%rax,1), %xmm1
	subsd	40(%rsp,%rax,1), %xmm1
	mulsd	%xmm6, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, 0(%r9,%rax,1)
	addq	$8, %rax
	cmpq	$40, %rax
	jb	.Lstar_right_flux_loop
	jmp	.Lnext_face

.Lzero_flux:
	pxor	%xmm0, %xmm0
	movupd	%xmm0, 0(%r9)
	movupd	%xmm0, 16(%r9)
	movsd	%xmm0, 32(%r9)
	jmp	.Lnext_face

.Lcopy_fl:
	movupd	80(%rsp), %xmm0
	movupd	%xmm0, 0(%r9)
	movupd	96(%rsp), %xmm0
	movupd	%xmm0, 16(%r9)
	movsd	112(%rsp), %xmm0
	movsd	%xmm0, 32(%r9)
	jmp	.Lnext_face

.Lcopy_fr:
	movupd	120(%rsp), %xmm0
	movupd	%xmm0, 0(%r9)
	movupd	136(%rsp), %xmm0
	movupd	%xmm0, 16(%r9)
	movsd	152(%rsp), %xmm0
	movsd	%xmm0, 32(%r9)

.Lnext_face:
	addq	$56, %rdx		# next L
	addq	$56, %rsi		# next R
	addq	$40, %r9		# next flux
	addq	$8, %rcx		# next shock element
	decq	%rdi
	jnz	.Lface_loop

	addq	$256, %rsp
	ret
	.size	spark_riemann, .-spark_riemann

	.section	.rodata
	.align	8
.Lhalf:
	.double	0.5

	.section	.note.GNU-stack,"",@progbits
