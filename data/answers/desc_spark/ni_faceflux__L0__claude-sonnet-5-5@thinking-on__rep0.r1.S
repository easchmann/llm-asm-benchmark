	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function

# Frame layout (relative to %rbp, which equals the frame base):
#   0 tiny, 8 smalldens, 16 smallpres, 24 cvisc, 32 hybrid, 40 shock
#   64 prevp[7], 128 qm[7], 192 qp[7]
#   256 ul, 304 ur, 352 fl, 400 fr, 448 us

ni_faceflux:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$520, %rsp
	movq	%rsp, %rbp
	movsd	%xmm0, 0(%rbp)
	movsd	%xmm1, 8(%rbp)
	movsd	%xmm2, 16(%rbp)
	movsd	%xmm3, 24(%rbp)
	movq	%rcx, 32(%rbp)
	movq	%rdx, 40(%rbp)
	movq	%rdi, %r14
	movq	%r8, %r15
	leaq	112(%rsi), %r13
	movq	$-1, %r12

.Lmain:
	cmpq	%r14, %r12
	jg	.Ldone
	call	.Lflat
	call	.Lrecon
	testq	%r12, %r12
	js	.Lcopyprev
	leaq	(%r12,%r12,4), %rax
	leaq	(%r15,%rax,8), %rbx
	leaq	64(%rbp), %rdi
	leaq	128(%rbp), %rsi
	xorl	%edx, %edx
	cmpq	$0, 32(%rbp)
	je	.Lnohyb
	movq	40(%rbp), %rax
	movq	(%rax,%r12,8), %rcx
	orq	8(%rax,%r12,8), %rcx
	setne	%dl
.Lnohyb:
	movq	%rbx, %rcx
	call	.Lriemann
	movsd	24(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jp	.Lvisc
	jne	.Lvisc
	jmp	.Lcopyprev
.Lvisc:
	movsd	-48(%r13), %xmm15
	subsd	8(%r13), %xmm15
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm15
	mulsd	24(%rbp), %xmm15
	leaq	-56(%r13), %rdi
	leaq	256(%rbp), %rsi
	call	.Lcons
	movq	%r13, %rdi
	leaq	304(%rbp), %rsi
	call	.Lcons
	xorl	%eax, %eax
.Lviscloop:
	movsd	256(%rbp,%rax), %xmm0
	subsd	304(%rbp,%rax), %xmm0
	mulsd	%xmm15, %xmm0
	addsd	(%rbx,%rax), %xmm0
	movsd	%xmm0, (%rbx,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jb	.Lviscloop
.Lcopyprev:
	movups	192(%rbp), %xmm0
	movups	%xmm0, 64(%rbp)
	movups	208(%rbp), %xmm0
	movups	%xmm0, 80(%rbp)
	movups	224(%rbp), %xmm0
	movups	%xmm0, 96(%rbp)
	movsd	240(%rbp), %xmm0
	movsd	%xmm0, 112(%rbp)
	incq	%r12
	addq	$56, %r13
	jmp	.Lmain

.Ldone:
	addq	$520, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

# ---------------------------------------------------------------
# flattening: r13 = &Q(c,0); result in xmm15
.Lflat:
	movsd	88(%r13), %xmm0
	subsd	-24(%r13), %xmm0
	andpd	absmask(%rip), %xmm0
	movsd	144(%r13), %xmm1
	subsd	-80(%r13), %xmm1
	andpd	absmask(%rip), %xmm1
	maxsd	c1e99(%rip), %xmm1
	movapd	%xmm0, %xmm3
	divsd	%xmm1, %xmm3
	movsd	40(%r13), %xmm2
	mulsd	32(%r13), %xmm2
	movapd	%xmm0, %xmm4
	divsd	%xmm2, %xmm4
	movsd	c085(%rip), %xmm5
	subsd	%xmm3, %xmm5
	divsd	c010(%rip), %xmm5
	minsd	kone(%rip), %xmm5
	xorpd	%xmm6, %xmm6
	maxsd	%xmm6, %xmm5
	movsd	kone(%rip), %xmm15
	movsd	64(%r13), %xmm7
	ucomisd	8(%r13), %xmm7
	jae	.Lflatend
	movsd	c075(%rip), %xmm8
	subsd	%xmm4, %xmm8
	divsd	c05(%rip), %xmm8
	minsd	kone(%rip), %xmm8
	maxsd	%xmm8, %xmm5
	movapd	%xmm5, %xmm15
.Lflatend:
	minsd	kone(%rip), %xmm15
	ret

# ---------------------------------------------------------------
# reconstruct: r13 = &Q(c,0), xmm15 = f; writes qm (128) and qp (192)
.Lrecon:
	xorl	%ebx, %ebx
.Lreconloop:
	leaq	(%r13,%rbx), %rax
	movsd	-112(%rax), %xmm0
	movsd	-56(%rax), %xmm1
	movsd	0(%rax), %xmm2
	movsd	56(%rax), %xmm3
	movsd	112(%rax), %xmm4
	# b1
	movapd	%xmm0, %xmm5
	movapd	%xmm1, %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm2, %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	k1312(%rip), %xmm5
	movapd	%xmm1, %xmm6
	mulsd	kfour(%rip), %xmm6
	movapd	%xmm0, %xmm11
	subsd	%xmm6, %xmm11
	movapd	%xmm2, %xmm6
	mulsd	kthree(%rip), %xmm6
	addsd	%xmm6, %xmm11
	mulsd	%xmm11, %xmm11
	mulsd	kquarter(%rip), %xmm11
	addsd	%xmm5, %xmm11
	# b2
	movapd	%xmm2, %xmm6
	addsd	%xmm6, %xmm6
	movapd	%xmm1, %xmm5
	subsd	%xmm6, %xmm5
	addsd	%xmm3, %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	k1312(%rip), %xmm5
	movapd	%xmm1, %xmm12
	subsd	%xmm3, %xmm12
	mulsd	%xmm12, %xmm12
	mulsd	kquarter(%rip), %xmm12
	addsd	%xmm5, %xmm12
	# b3
	movapd	%xmm3, %xmm6
	addsd	%xmm6, %xmm6
	movapd	%xmm2, %xmm5
	subsd	%xmm6, %xmm5
	addsd	%xmm4, %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	k1312(%rip), %xmm5
	movapd	%xmm2, %xmm13
	mulsd	kthree(%rip), %xmm13
	movapd	%xmm3, %xmm6
	mulsd	kfour(%rip), %xmm6
	subsd	%xmm6, %xmm13
	addsd	%xmm4, %xmm13
	mulsd	%xmm13, %xmm13
	mulsd	kquarter(%rip), %xmm13
	addsd	%xmm5, %xmm13
	# tau
	movapd	%xmm11, %xmm14
	subsd	%xmm13, %xmm14
	andpd	absmask(%rip), %xmm14
	addsd	keps(%rip), %xmm11
	movapd	%xmm14, %xmm5
	divsd	%xmm11, %xmm5
	addsd	kone(%rip), %xmm5
	movapd	%xmm5, %xmm11
	addsd	keps(%rip), %xmm12
	movapd	%xmm14, %xmm5
	divsd	%xmm12, %xmm5
	addsd	kone(%rip), %xmm5
	movapd	%xmm5, %xmm12
	addsd	keps(%rip), %xmm13
	movapd	%xmm14, %xmm5
	divsd	%xmm13, %xmm5
	addsd	kone(%rip), %xmm5
	movapd	%xmm5, %xmm13
	# cp1
	movapd	%xmm0, %xmm5
	addsd	%xmm5, %xmm5
	movapd	%xmm1, %xmm14
	mulsd	kseven(%rip), %xmm14
	subsd	%xmm14, %xmm5
	movapd	%xmm2, %xmm14
	mulsd	keleven(%rip), %xmm14
	addsd	%xmm14, %xmm5
	divsd	ksix(%rip), %xmm5
	# cp2
	movapd	%xmm2, %xmm6
	mulsd	kfive(%rip), %xmm6
	subsd	%xmm1, %xmm6
	movapd	%xmm3, %xmm14
	addsd	%xmm14, %xmm14
	addsd	%xmm14, %xmm6
	divsd	ksix(%rip), %xmm6
	# cp3
	movapd	%xmm2, %xmm7
	addsd	%xmm7, %xmm7
	movapd	%xmm3, %xmm14
	mulsd	kfive(%rip), %xmm14
	addsd	%xmm14, %xmm7
	subsd	%xmm4, %xmm7
	divsd	ksix(%rip), %xmm7
	# cm1
	movapd	%xmm1, %xmm8
	mulsd	kfive(%rip), %xmm8
	subsd	%xmm0, %xmm8
	movapd	%xmm2, %xmm14
	addsd	%xmm14, %xmm14
	addsd	%xmm14, %xmm8
	divsd	ksix(%rip), %xmm8
	# cm2
	movapd	%xmm1, %xmm9
	addsd	%xmm9, %xmm9
	movapd	%xmm2, %xmm14
	mulsd	kfive(%rip), %xmm14
	addsd	%xmm14, %xmm9
	subsd	%xmm3, %xmm9
	divsd	ksix(%rip), %xmm9
	# cm3
	movapd	%xmm2, %xmm10
	mulsd	keleven(%rip), %xmm10
	movapd	%xmm3, %xmm14
	mulsd	kseven(%rip), %xmm14
	subsd	%xmm14, %xmm10
	movapd	%xmm4, %xmm14
	addsd	%xmm14, %xmm14
	addsd	%xmm14, %xmm10
	divsd	ksix(%rip), %xmm10
	# up
	movapd	%xmm11, %xmm0
	mulsd	kp1(%rip), %xmm0
	movapd	%xmm12, %xmm1
	mulsd	kp6(%rip), %xmm1
	movapd	%xmm13, %xmm3
	mulsd	kp3(%rip), %xmm3
	movapd	%xmm0, %xmm4
	addsd	%xmm1, %xmm4
	addsd	%xmm3, %xmm4
	divsd	%xmm4, %xmm0
	mulsd	%xmm5, %xmm0
	divsd	%xmm4, %xmm1
	mulsd	%xmm6, %xmm1
	divsd	%xmm4, %xmm3
	mulsd	%xmm7, %xmm3
	addsd	%xmm1, %xmm0
	addsd	%xmm3, %xmm0
	# um
	movapd	%xmm11, %xmm1
	mulsd	kp3(%rip), %xmm1
	movapd	%xmm12, %xmm3
	mulsd	kp6(%rip), %xmm3
	movapd	%xmm13, %xmm4
	mulsd	kp1(%rip), %xmm4
	movapd	%xmm1, %xmm14
	addsd	%xmm3, %xmm14
	addsd	%xmm4, %xmm14
	divsd	%xmm14, %xmm1
	mulsd	%xmm8, %xmm1
	divsd	%xmm14, %xmm3
	mulsd	%xmm9, %xmm3
	divsd	%xmm14, %xmm4
	mulsd	%xmm10, %xmm4
	addsd	%xmm3, %xmm1
	addsd	%xmm4, %xmm1
	# blend with f
	movsd	kone(%rip), %xmm14
	subsd	%xmm15, %xmm14
	mulsd	%xmm15, %xmm1
	movapd	%xmm14, %xmm5
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm1
	mulsd	%xmm15, %xmm0
	movapd	%xmm14, %xmm5
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm0
	# monotonicity check
	movapd	%xmm0, %xmm5
	subsd	%xmm2, %xmm5
	movapd	%xmm2, %xmm6
	subsd	%xmm1, %xmm6
	mulsd	%xmm6, %xmm5
	xorpd	%xmm7, %xmm7
	ucomisd	%xmm5, %xmm7
	jb	.Lnoflat
	movapd	%xmm2, %xmm0
	movapd	%xmm2, %xmm1
.Lnoflat:
	movsd	%xmm1, 128(%rbp,%rbx)
	movsd	%xmm0, 192(%rbp,%rbx)
	addq	$8, %rbx
	cmpq	$56, %rbx
	jb	.Lreconloop
	movsd	128(%rbp), %xmm0
	maxsd	8(%rbp), %xmm0
	movsd	%xmm0, 128(%rbp)
	movsd	160(%rbp), %xmm0
	maxsd	16(%rbp), %xmm0
	movsd	%xmm0, 160(%rbp)
	movsd	192(%rbp), %xmm0
	maxsd	8(%rbp), %xmm0
	movsd	%xmm0, 192(%rbp)
	movsd	224(%rbp), %xmm0
	maxsd	16(%rbp), %xmm0
	movsd	%xmm0, 224(%rbp)
	ret

# ---------------------------------------------------------------
# cons: rdi = prim state, rsi = out[5]
.Lcons:
	movsd	(%rdi), %xmm0
	movsd	%xmm0, (%rsi)
	movapd	%xmm0, %xmm1
	mulsd	8(%rdi), %xmm1
	movsd	%xmm1, 8(%rsi)
	movapd	%xmm0, %xmm1
	mulsd	16(%rdi), %xmm1
	movsd	%xmm1, 16(%rsi)
	movapd	%xmm0, %xmm1
	mulsd	24(%rdi), %xmm1
	movsd	%xmm1, 24(%rsi)
	movsd	8(%rdi), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	16(%rdi), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	24(%rdi), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	mulsd	khalf(%rip), %xmm0
	mulsd	%xmm1, %xmm0
	addsd	48(%rdi), %xmm0
	movsd	%xmm0, 32(%rsi)
	ret

# phys: rdi = prim, rsi = u, rdx = f out
.Lphys:
	movsd	8(%rdi), %xmm0
	movsd	32(%rdi), %xmm1
	movsd	(%rsi), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, (%rdx)
	movsd	8(%rsi), %xmm2
	mulsd	%xmm0, %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, 8(%rdx)
	movsd	16(%rsi), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, 16(%rdx)
	movsd	24(%rsi), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, 24(%rdx)
	movsd	32(%rsi), %xmm2
	addsd	%xmm1, %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, 32(%rdx)
	ret

	.macro COPY5
	movups	(%rdx), %xmm0
	movups	%xmm0, (%r11)
	movups	16(%rdx), %xmm0
	movups	%xmm0, 16(%r11)
	movsd	32(%rdx), %xmm0
	movsd	%xmm0, 32(%r11)
	.endm

	.macro FIN r, o
	movapd	\r, %xmm0
	subsd	\o(%rsi), %xmm0
	mulsd	%xmm6, %xmm0
	addsd	\o(%rdx), %xmm0
	movsd	%xmm0, \o(%r11)
	.endm

# riemann: rdi = L, rsi = R, edx = hll, rcx = F
.Lriemann:
	movq	%rdi, %r8
	movq	%rsi, %r9
	movq	%rdx, %r10
	movq	%rcx, %r11
	movsd	(%r8), %xmm0
	minsd	(%r9), %xmm0
	minsd	32(%r8), %xmm0
	minsd	32(%r9), %xmm0
	movsd	0(%rbp), %xmm1
	ucomisd	%xmm0, %xmm1
	jbe	.Lrnormal
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, (%r11)
	movsd	%xmm0, 8(%r11)
	movsd	%xmm0, 16(%r11)
	movsd	%xmm0, 24(%r11)
	movsd	%xmm0, 32(%r11)
	ret
.Lrnormal:
	movsd	40(%r8), %xmm0
	mulsd	32(%r8), %xmm0
	divsd	(%r8), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	40(%r9), %xmm1
	mulsd	32(%r9), %xmm1
	divsd	(%r9), %xmm1
	sqrtsd	%xmm1, %xmm1
	movsd	8(%r8), %xmm4
	subsd	%xmm0, %xmm4
	movsd	8(%r9), %xmm6
	subsd	%xmm1, %xmm6
	minsd	%xmm6, %xmm4
	movsd	8(%r8), %xmm5
	addsd	%xmm0, %xmm5
	movsd	8(%r9), %xmm7
	addsd	%xmm1, %xmm7
	maxsd	%xmm7, %xmm5
	movq	%r8, %rdi
	leaq	256(%rbp), %rsi
	call	.Lcons
	movq	%r9, %rdi
	leaq	304(%rbp), %rsi
	call	.Lcons
	movq	%r8, %rdi
	leaq	256(%rbp), %rsi
	leaq	352(%rbp), %rdx
	call	.Lphys
	movq	%r9, %rdi
	leaq	304(%rbp), %rsi
	leaq	400(%rbp), %rdx
	call	.Lphys
	xorpd	%xmm0, %xmm0
	testq	%r10, %r10
	jz	.Lexact
	# HLL
	ucomisd	%xmm0, %xmm4
	ja	.Luseleft
	ucomisd	%xmm5, %xmm0
	ja	.Luseright
	movapd	%xmm5, %xmm6
	mulsd	%xmm4, %xmm6
	movapd	%xmm5, %xmm7
	subsd	%xmm4, %xmm7
	xorl	%eax, %eax
.Lhllloop:
	movsd	352(%rbp,%rax), %xmm0
	mulsd	%xmm5, %xmm0
	movsd	400(%rbp,%rax), %xmm1
	mulsd	%xmm4, %xmm1
	subsd	%xmm1, %xmm0
	movsd	304(%rbp,%rax), %xmm1
	subsd	256(%rbp,%rax), %xmm1
	mulsd	%xmm6, %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm7, %xmm0
	movsd	%xmm0, (%r11,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jb	.Lhllloop
	ret
.Lexact:
	ucomisd	%xmm0, %xmm4
	jae	.Luseleft
	ucomisd	%xmm5, %xmm0
	ja	.Luseright
	movapd	%xmm4, %xmm0
	subsd	8(%r8), %xmm0
	mulsd	(%r8), %xmm0
	movapd	%xmm5, %xmm1
	subsd	8(%r9), %xmm1
	mulsd	(%r9), %xmm1
	movapd	%xmm1, %xmm2
	mulsd	8(%r9), %xmm2
	movapd	%xmm0, %xmm3
	mulsd	8(%r8), %xmm3
	subsd	%xmm3, %xmm2
	addsd	32(%r8), %xmm2
	subsd	32(%r9), %xmm2
	movapd	%xmm1, %xmm3
	subsd	%xmm0, %xmm3
	divsd	%xmm3, %xmm2
	movapd	%xmm2, %xmm3
	subsd	8(%r8), %xmm3
	mulsd	%xmm0, %xmm3
	addsd	32(%r8), %xmm3
	xorpd	%xmm9, %xmm9
	ucomisd	%xmm9, %xmm2
	jae	.Lstarleft
	movq	%r9, %rdi
	leaq	304(%rbp), %rsi
	leaq	400(%rbp), %rdx
	movapd	%xmm5, %xmm6
	jmp	.Lstar
.Lstarleft:
	movq	%r8, %rdi
	leaq	256(%rbp), %rsi
	leaq	352(%rbp), %rdx
	movapd	%xmm4, %xmm6
.Lstar:
	movapd	%xmm6, %xmm7
	subsd	8(%rdi), %xmm7
	movapd	%xmm6, %xmm8
	subsd	%xmm2, %xmm8
	movsd	(%rdi), %xmm9
	mulsd	%xmm7, %xmm9
	divsd	%xmm8, %xmm9
	movapd	%xmm9, %xmm10
	mulsd	%xmm2, %xmm10
	movsd	16(%rsi), %xmm11
	mulsd	%xmm7, %xmm11
	divsd	%xmm8, %xmm11
	movsd	24(%rsi), %xmm12
	mulsd	%xmm7, %xmm12
	divsd	%xmm8, %xmm12
	movsd	32(%rsi), %xmm13
	mulsd	%xmm7, %xmm13
	movapd	%xmm3, %xmm0
	mulsd	%xmm2, %xmm0
	addsd	%xmm0, %xmm13
	movsd	32(%rdi), %xmm0
	mulsd	8(%rdi), %xmm0
	subsd	%xmm0, %xmm13
	divsd	%xmm8, %xmm13
	FIN	%xmm9, 0
	FIN	%xmm10, 8
	FIN	%xmm11, 16
	FIN	%xmm12, 24
	FIN	%xmm13, 32
	ret
.Luseleft:
	leaq	352(%rbp), %rdx
	COPY5
	ret
.Luseright:
	leaq	400(%rbp), %rdx
	COPY5
	ret

	.size	ni_faceflux, .-ni_faceflux

	.section .rodata
	.balign 16
absmask:
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
	.balign 8
k1312:	.quad	0x3FF1555555555555
kquarter:	.double 0.25
kone:	.double 1.0
khalf:	.double 0.5
kthree:	.double 3.0
kfour:	.double 4.0
kfive:	.double 5.0
ksix:	.double 6.0
kseven:	.double 7.0
keleven:	.double 11.0
keps:	.double 1e-36
c1e99:	.double 1e-99
c085:	.double 0.85
c010:	.double 0.10
c075:	.double 0.75
c05:	.double 0.5
kp1:	.double 0.1
kp3:	.double 0.3
kp6:	.double 0.6

	.section .note.GNU-stack,"",@progbits
