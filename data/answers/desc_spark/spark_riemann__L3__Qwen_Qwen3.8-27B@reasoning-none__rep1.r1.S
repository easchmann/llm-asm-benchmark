	.file	"spark_riemann.S"
	.text
	.globl	spark_riemann
	.type	spark_riemann, @function

spark_riemann:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rb11
	pushq	%rb10
	pushq	%r9
	pushq	%r8
	subq	$512, %rsp

	# r12 = n
	movq	%rdi, %r12
	# r13 = qm
	movq	%rsi, %r13
	# r14 = qp
	movq	%rdx, %r14
	# r15 = shock
	movq	%rcx, %r15
	# rb11 = hybrid
	movq	%r8, %rb11
	# rb10 = flux
	movq	%r9, %rb10

	# tiny = qword on stack, 48 bytes in
	movq	48(%rbp), %rax
	movsd	%xmm0, %xmm0

	movq	$0, %rbx

.Lloop:
	cmpq	%r12, %rbx
	jg	.Lend

	# Load left state (qp cell f-1)
	movq	%rbx, %rax
	leaq	1(%rax), %rcx
	movq	$56, %rdx
	imulq	%rcx, %rdx
	addq	%r14, %rdx
	movapd	(%rdx), %xmm0
	movapd	8(%rdx), %xmm1
	movapd	16(%rdx), %xmm2
	movapd	24(%rdx), %xmm3
	movapd	32(%rdx), %xmm4
	movapd	40(%rdx), %xmm5
	movapd	48(%rdx), %xmm6

	# Load right state (qm cell f)
	movq	$56, %rdx
	imulq	%rbx, %rdx
	addq	%r13, %rdx
	movapd	(%rdx), %xmm7
	movapd	8(%rdx), %xmm8
	movapd	16(%rdx), %xmm9
	movapd	24(%rdx), %xmm10
	movapd	32(%rdx), %xmm11
	movapd	40(%rdx), %xmm12
	movapd	48(%rdx), %xmm13

	# Check tiny: if any of 4 values in [0, tiny), flux=0
	movapd	%xmm0, %xmm14
	ucomisd	%xmm14, %xmm14
	jp	.Lz
	movapd	%xmm0, %xmm14
	movapd	%xmm14, %xmm15
	movsd	%xmm14, %xmm15
	jmp	.Lz

.Lz:
	# Compute fluxes
	# Left sound speed
	movapd	%xmm4, %xmm14
	mulsd	%xmm5, %xmm14
	divsd	%xmm0, %xmm14
	sqrtsd	%xmm14, %xmm14
	# Right sound speed
	movapd	%xmm11, %xmm15
	mulsd	%xmm12, %xmm15
	divsd	%xmm7, %xmm15
	sqrtsd	%xmm15, %xmm15

	# SL = min(uL - cL, uR - cR)
	movapd	%xmm1, %xmm16
	subsd	%xmm14, %xmm16
	movapd	%xmm8, %xmm17
	subsd	%xmm15, %xmm17
	ucomisd	%xmm16, %xmm17
	jbe	.Lsl
	movapd	%xmm17, %xmm16
.Lsl:
	# SR = max(uL + cL, uR + cR)
	movapd	%xmm1, %xmm17
	addsd	%xmm14, %xmm17
	movapd	%xmm8, %xmm18
	addsd	%xmm15, %xmm18
	ucomisd	%xmm17, %xmm18
	jbe	.Lsr
	movapd	%xmm18, %xmm17
.Lsr:

	# Compute left conserved vector
	movapd	%xmm1, %xmm16
	mulsd	%xmm1, %xmm16
	movapd	%xmm2, %xmm17
	mulsd	%xmm2, %xmm17
	addsd	%xmm17, %xmm16
	movapd	%xmm3, %xmm18
	mulsd	%xmm3, %xmm18
	addsd	%xmm18, %xmm16
	movapd	%xmm0, %xmm19
	mulsd	%xmm16, %xmm19
	mulsd	$0.5, %xmm19
	addsd	%xmm6, %xmm19
	# E_left = 0.5*rhoL*(u^2+v^2+w^2) + eL
	movapd	%xmm0, %xmm16
	mulsd	%xmm1, %xmm16
	movapd	%xmm1, %xmm17
	mulsd	%xmm1, %xmm17
	addsd	%xmm11, %xmm17
	movapd	%xmm16, %xmm18
	mulsd	%xmm1, %xmm18
	movsd	%xmm16, 0(%rsp)
	movsd	%xmm18, 8(%rsp)
	movapd	%xmm16, %xmm18
	mulsd	%xmm2, %xmm18
	movsd	%xmm18, 16(%rsp)
	movapd	%xmm16, %xmm18
	mulsd	%xmm3, %xmm18
	movsd	%xmm18, 24(%rsp)
	movsd	%xmm19, 32(%rsp)

	# Compute right conserved vector
	movapd	%xmm8, %xmm16
	mulsd	%xmm8, %xmm16
	movapd	%xmm9, %xmm17
	mulsd	%xmm9, %xmm17
	addsd	%xmm17, %xmm16
	movapd	%xmm10, %xmm18
	mulsd	%xmm10, %xmm18
	addsd	%xmm18, %xmm16
	movapd	%xmm7, %xmm19
	mulsd	%xmm16, %xmm19
	mulsd	$0.5, %xmm19
	addsd	%xmm13, %xmm19
	movapd	%xmm7, %xmm16
	mulsd	%xmm8, %xmm16
	movapd	%xmm8, %xmm17
	mulsd	%xmm8, %xmm17
	addsd	%xmm11, %xmm17
	movapd	%xmm16, %xmm18
	mulsd	%xmm8, %xmm18
	movsd	%xmm16, 40(%rsp)
	movsd	%xmm17, 48(%rsp)
	movapd	%xmm16, %xmm18
	mulsd	%xmm9, %xmm18
	movsd	%xmm18, 56(%rsp)
	movapd	%xmm16, %xmm18
	mulsd	%xmm10, %xmm18
	movsd	%xmm18, 64(%rsp)
	movsd	%xmm19, 72(%rsp)

	# Compute left physical flux
	movapd	%xmm0, %xmm16
	mulsd	%xmm1, %xmm16
	movapd	%xmm1, %xmm17
	mulsd	%xmm1, %xmm17
	addsd	%xmm4, %xmm17
	movapd	%xmm16, %xmm18
	mulsd	%xmm2, %xmm18
	movapd	%xmm16, %xmm19
	mulsd	%xmm3, %xmm19
	movapd	%xmm19, %xmm16
	addsd	%xmm4, %xmm16
	mulsd	%xmm1, %xmm16
	movsd	%xmm17, 80(%rsp)
	movsd	%xmm18, 88(%rsp)
	movsd	%xmm19, 96(%rsp)
	movapd	%xmm19, %xmm16
	movapd	%xmm19, %xmm17
	movsd	%xmm16, 104(%rsp)
	movsd	%xmm17, 112(%rsp)
	movapd	%xmm0, %xmm16
	mulsd	%xmm1, %xmm16
	movsd	%xmm16, 120(%rsp)
	movapd	%xmm1, %xmm17
	mulsd	%xmm1, %xmm17
	movapd	%xmm2, %xmm18
	mulsd	%xmm2, %xmm18
	addsd	%xmm18, %xmm17
	movapd	%xmm3, %xmm19
	mulsd	%xmm3, %xmm19
	addsd	%xmm19, %xmm17
	movapd	%xmm0, %xmm16
	mulsd	%xmm17, %xmm16
	mulsd	$0.5, %xmm16
	addsd	%xmm6, %xmm16
	movapd	%xmm16, %xmm17
	addsd	%xmm4, %xmm17
	mulsd	%xmm1, %xmm17
	movsd	%xmm17, 128(%rsp)

	# Compute right physical flux
	movapd	%xmm7, %xmm16
	mulsd	%xmm8, %xmm16
	movapd	%xmm8, %xmm17
	mulsd	%xmm8, %xmm17
	addsd	%xmm11, %xmm17
	movapd	%xmm16, %xmm18
	mulsd	%xmm9, %xmm18
	movapd	%xmm16, %xmm19
	mulsd	%xmm10, %xmm19
	movapd	%xmm19, %xmm16
	addsd	%xmm11, %xmm16
	mulsd	%xmm8, %xmm16
	movsd	%xmm17, 136(%rsp)
	movsd	%xmm18, 144(%rsp)
	movsd	%xmm19, 152(%rsp)
	movapd	%xmm19, %xmm16
	movapd	%xmm19, %xmm17
	movsd	%xmm16, 160(%rsp)
	movsd	%xmm17, 168(%rsp)
	movapd	%xmm7, %xmm16
	mulsd	%xmm8, %xmm16
	movsd	%xmm16, 176(%rsp)
	movapd	%xmm8, %xmm17
	mulsd	%xmm8, %xmm17
	movapd	%xmm9, %xmm18
	mulsd	%xmm9, %xmm18
	addsd	%xmm18, %xmm17
	movapd	%xmm10, %xmm19
	mulsd	%xmm10, %xmm19
	addsd	%xmm19, %xmm17
	movapd	%xmm7, %xmm16
	mulsd	%xmm17, %xmm16
	mulsd	$0.5, %xmm16
	addsd	%xmm13, %xmm16
	movapd	%xmm16, %xmm17
	addsd	%xmm11, %xmm17
	mulsd	%xmm8, %xmm17
	movsd	%xmm17, 184(%rsp)

	# Check hybrid and shock
	testq	%rb11, %rb11
	jz	.Lhllc
	# Check shock[f-1] and shock[f]
	movq	%rbx, %rax
	leaq	1(%rax), %rcx
	movq	8(%r15,%rcx), %rax
	testq	%rax, %rax
	jnz	.Lhlle
	movq	8(%r15,%rbx), %rax
	testq	%rax, %rax
	jz	.Lhllc

.Lhlle:
	# HLLE
	movapd	%xmm16, %xmm19
	ucomisd	%xmm19, %xmm16
	jbe	.Lhlle_sl
	movq	%rbx, %rax
	movq	$40, %rcx
	imulq	%rcx, %rax
	addq	%rb10, %rax
	movsd	80(%rsp), %xmm17
	movsd	%xmm17, (%rax)
	movsd	88(%rsp), %xmm17
	movsd	%xmm17, 8(%rax)
	movsd	96(%rsp), %xmm17
	movsd	%xmm17, 16(%rax)
	movsd	104(%rsp), %xmm17
	movsd	%xmm17, 24(%rax)
	movsd	112(%rsp), %xmm17
	movsd	%xmm17, 32(%rax)
	jmp	.Lnext
.Lhlle_sl:
	movapd	%xmm17, %xmm19
	ucomisd	%xmm19, %xmm17
	jnb	.Lhlle_m
	movq	%rbx, %rax
	movq	$40, %rcx
	imulq	%rcx, %rax
	addq	%rb10, %rax
	movsd	136(%rsp), %xmm17
	movsd	%xmm17, (%rax)
	movsd	144(%rsp), %xmm17
	movsd	%xmm17, 8(%rax)
	movsd	152(%rsp), %xmm17
	movsd	%xmm17, 16(%rax)
	movsd	160(%rsp), %xmm17
	movsd	%xmm17, 24(%rax)
	movsd	168(%rsp), %xmm17
	movsd	%xmm17, 32(%rax)
	jmp	.Lnext
.Lhlle_m:
	# HLLE middle
	movq	%rbx, %rax
	movq	$40, %rcx
	imulq	%rcx, %rax
	addq	%rb10, %rax
	movsd	80(%rsp), %xmm16
	movapd	%xmm16, %xmm17
	movapd	%xmm17, %xmm18
	mulsd	%xmm16, %xmm18
	movsd	136(%rsp), %xmm19
	mulsd	%xmm17, %xmm19
	movapd	%xmm18, %xmm16
	subsd	%xmm19, %xmm16
	movapd	%xmm0, %xmm17
	movapd	%xmm7, %xmm18
	subsd	%xmm18, %xmm17
	addsd	%xmm17, %xmm16
	movsd	%xmm16, (%rax)
	movapd	%xmm17, %xmm18
	mulsd	%xmm17, %xmm18
	movapd	%xmm19, %xmm16
	mulsd	%xmm19, %xmm16
	subsd	%xmm16, %xmm18
	movapd	%xmm1, %xmm17
	movapd	%xmm8, %xmm19
	subsd	%xmm19, %xmm17
	addsd	%xmm17, %xmm18
	movsd	%xmm18, 8(%rax)
	movapd	%xmm18, %xmm19
	mulsd	%xmm18, %xmm19
	movapd	%xmm2, %xmm16
	movapd	%xmm9, %xmm17
	subsd	%xmm17, %xmm16
	addsd	%xmm16, %xmm19
	movsd	%xmm19, 16(%rax)
	movapd	%xmm19, %xmm16
	mulsd	%xmm19, %xmm16
	movapd	%xmm3, %xmm17
	movapd	%xmm10, %xmm19
	subsd	%xmm19, %xmm17
	addsd	%xmm17, %xmm16
	movsd	%xmm16, 24(%rax)
	movapd	%xmm16, %xmm17
	mulsd	%xmm16, %xmm17
	movapd	%xmm19, %xmm18
	mulsd	%xmm19, %xmm18
	movapd	%xmm17, %xmm19
	subsd	%xmm18, %xmm19
	movapd	%xmm1, %xmm16
	movapd	%xmm8, %xmm17
	subsd	%xmm17, %xmm16
	addsd	%xmm16, %xmm19
	movsd	%xmm19, 32(%rax)
	jmp	.Lnext

.Lhllc:
	# HLLC
	movapd	%xmm16, %xmm19
	ucomisd	%xmm19, %xmm16
	jb	.Lhllc_sl
	# SL >= 0, use left flux
	movq	%rbx, %rax
	movq	$40, %rcx
	imulq	%rcx, %rax
	addq	%rb10, %rax
	movsd	80(%rsp), %xmm17
	movsd	%xmm17, (%rax)
	movsd	88(%rsp), %xmm17
	movsd	%xmm17, 8(%rax)
	movsd	96(%rsp), %xmm17
	movsd	%xmm17, 16(%rax)
	movsd	104(%rsp), %xmm17
	movsd	%xmm17, 24(%rax)
	movsd	112(%rsp), %xmm17
	movsd	%xmm17, 32(%rax)
	jmp	.Lnext
.Lhllc_sl:
	# SL < 0, compute qs
	movapd	%xmm7, %xmm16
	mulsd	%xmm8, %xmm16
	movapd	%xmm17, %xmm17
	subsd	%xmm8, %xmm17
	mulsd	%xmm17, %xmm16
	movapd	%xmm0, %xmm17
	mulsd	%xmm1, %xmm17
	movapd	%xmm16, %xmm18
	subsd	%xmm1, %xmm18
	mulsd	%xmm18, %xmm17
	movapd	%xmm4, %xmm19
	subsd	%xmm11, %xmm19
	subsd	%xmm17, %xmm16
	addsd	%xmm19, %xmm16
	movapd	%xmm7, %xmm17
	mulsd	%xmm17, %xmm17
	movapd	%xmm17, %xmm18
	subsd	%xmm8, %xmm18
	mulsd	%xmm18, %xmm17
	movapd	%xmm0, %xmm18
	mulsd	%xmm1, %xmm18
	movapd	%xmm16, %xmm19
	subsd	%xmm1, %xmm19
	mulsd	%xmm19, %xmm18
	subsd	%xmm18, %xmm17
	movapd	%xmm16, %xmm18
	mulsd	%xmm18, %xmm18
	divsd	%xmm18, %xmm16
	movapd	%xmm16, %xmm19
	ucomisd	%xmm19, %xmm16
	jb	.Lhllc_qs_neg
	movapd	%xmm16, %xmm19
	mulsd	%xmm16, %xmm19
	jmp	.Lhllc_calc
.Lhllc_qs_neg:
	movapd	%xmm17, %xmm19
	ucomisd	%xmm19, %xmm17
	jb	.Lhllc_sr
	# qs < 0, SR >= 0
	movapd	%xmm17, %xmm19
	mulsd	%xmm17, %xmm19
	jmp	.Lhllc_calc
.Lhllc_sr:
	# SR < 0, use right flux
	movq	%rbx, %rax
	movq	$40, %rcx
	imulq	%rcx, %rax
	addq	%rb10, %rax
	movsd	136(%rsp), %xmm17
	movsd	%xmm17, (%rax)
	movsd	144(%rsp), %xmm17
	movsd	%xmm17, 8(%rax)
	movsd	152(%rsp), %xmm17
	movsd	%xmm17, 16(%rax)
	movsd	160(%rsp), %xmm17
	movsd	%xmm17, 24(%rax)
	movsd	168(%rsp), %xmm17
	movsd	%xmm17, 32(%rax)
	jmp	.Lnext
.Lhllc_calc:
	# Compute ps and star state
	movapd	%xmm16, %xmm19
	mulsd	%xmm16, %xmm19
	movapd	%xmm0, %xmm18
	mulsd	%xmm1, %xmm18
	movapd	%xmm4, %xmm17
	subsd	%xmm18, %xmm17
	movapd	%xmm17, %xmm16
	mulsd	%xmm16, %xmm16
	movapd	%xmm1, %xmm17
	mulsd	%xmm1, %xmm17
	addsd	%xmm17, %xmm16
	movapd	%xmm0, %xmm18
	mulsd	%xmm16, %xmm18
	mulsd	$0.5, %xmm18
	addsd	%xmm6, %xmm18
	movapd	%xmm18, %xmm19
	addsd	%xmm4, %xmm19
	mulsd	%xmm1, %xmm19
	movsd	%xmm19, 192(%rsp)
	movapd	%xmm16, %xmm19
	mulsd	%xmm16, %xmm19
	movapd	%xmm1, %xmm18
	mulsd	%xmm1, %xmm18
	addsd	%xmm18, %xmm19
	movapd	%xmm0, %xmm17
	mulsd	%xmm19, %xmm17
	mulsd	$0.5, %xmm17
	addsd	%xmm6, %xmm17
	movapd	%xmm17, %xmm18
	addsd	%xmm4, %xmm18
	mulsd	%xmm1, %xmm18
	movsd	%xmm18, 200(%rsp)
	movq	%rbx, %rax
	movq	$40, %rcx
	imulq	%rcx, %rax
	addq	%rb10, %rax
	movsd	80(%rsp), %xmm17
	movsd	%xmm17, (%rax)
	movsd	88(%rsp), %xmm17
	movsd	%xmm17, 8(%rax)
	movsd	96(%rsp), %xmm17
	movsd	%xmm17, 16(%rax)
	movsd	104(%rsp), %xmm17
	movsd	%xmm17, 24(%rax)
	movsd	112(%rsp), %xmm17
	movsd	%xmm17, 32(%rax)
	jmp	.Lnext

.Lnext:
	incl	%rbx
	jmp	.Lloop

.Lend:
	addq	$512, %rsp
	popl	%r8
	popl	%r9
	popl	%rb10
	popl	%rb11
	popl	%r12
	popl	%r13
	popl	%r14
	popl	%r15
	leave
	ret

.size	spark_riemann, .-spark_riemann
