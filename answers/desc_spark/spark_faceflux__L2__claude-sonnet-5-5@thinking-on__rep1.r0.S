	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function

# ---------------------------------------------------------------
# macros
# ---------------------------------------------------------------
# FU: from state at \base(%rsp) compute F (at \foff), U (at \uoff), E (at \eoff)
	.macro FU base, foff, uoff, eoff
	movsd	\base(%rsp),%xmm0
	movsd	\base+8(%rsp),%xmm1
	movsd	\base+16(%rsp),%xmm2
	movsd	\base+24(%rsp),%xmm3
	movsd	\base+32(%rsp),%xmm4
	movapd	%xmm0,%xmm5
	mulsd	%xmm1,%xmm5
	movapd	%xmm0,%xmm6
	mulsd	%xmm2,%xmm6
	movapd	%xmm0,%xmm7
	mulsd	%xmm3,%xmm7
	movsd	%xmm0,\uoff(%rsp)
	movsd	%xmm5,\uoff+8(%rsp)
	movsd	%xmm6,\uoff+16(%rsp)
	movsd	%xmm7,\uoff+24(%rsp)
	movsd	%xmm5,\foff(%rsp)
	movapd	%xmm5,%xmm8
	mulsd	%xmm1,%xmm8
	addsd	%xmm4,%xmm8
	movsd	%xmm8,\foff+8(%rsp)
	movapd	%xmm5,%xmm8
	mulsd	%xmm2,%xmm8
	movsd	%xmm8,\foff+16(%rsp)
	movapd	%xmm5,%xmm8
	mulsd	%xmm3,%xmm8
	movsd	%xmm8,\foff+24(%rsp)
	mulsd	%xmm1,%xmm1
	mulsd	%xmm2,%xmm2
	addsd	%xmm2,%xmm1
	mulsd	%xmm3,%xmm3
	addsd	%xmm3,%xmm1
	movsd	k_half(%rip),%xmm8
	mulsd	%xmm0,%xmm8
	mulsd	%xmm1,%xmm8
	addsd	\base+48(%rsp),%xmm8
	movsd	%xmm8,\eoff(%rsp)
	movsd	%xmm8,\uoff+32(%rsp)
	addsd	%xmm4,%xmm8
	mulsd	\base+8(%rsp),%xmm8
	movsd	%xmm8,\foff+32(%rsp)
	.endm

	.macro COPY5 off
	movups	\off(%rsp),%xmm0
	movups	\off+16(%rsp),%xmm1
	movsd	\off+32(%rsp),%xmm2
	movups	%xmm0,(%r15)
	movups	%xmm1,16(%r15)
	movsd	%xmm2,32(%r15)
	.endm

	.macro STAROUT i, uoff, foff, reg
	subsd	\uoff+\i(%rsp),\reg
	mulsd	%xmm8,\reg
	addsd	\foff+\i(%rsp),\reg
	movsd	\reg,\i(%r15)
	.endm

	.macro HLLCSIDE base, foff, uoff, eoff, soff
	movsd	\soff(%rsp),%xmm8
	movapd	%xmm8,%xmm1
	subsd	\base+8(%rsp),%xmm1
	movapd	%xmm8,%xmm2
	subsd	232(%rsp),%xmm2
	movsd	\base(%rsp),%xmm0
	movapd	%xmm0,%xmm3
	mulsd	%xmm1,%xmm3
	divsd	%xmm2,%xmm3
	movapd	%xmm3,%xmm4
	mulsd	232(%rsp),%xmm4
	movapd	%xmm0,%xmm5
	mulsd	\base+16(%rsp),%xmm5
	mulsd	%xmm1,%xmm5
	divsd	%xmm2,%xmm5
	movapd	%xmm0,%xmm6
	mulsd	\base+24(%rsp),%xmm6
	mulsd	%xmm1,%xmm6
	divsd	%xmm2,%xmm6
	movsd	\eoff(%rsp),%xmm7
	mulsd	%xmm1,%xmm7
	movsd	240(%rsp),%xmm9
	mulsd	232(%rsp),%xmm9
	addsd	%xmm9,%xmm7
	movsd	\base+32(%rsp),%xmm9
	mulsd	\base+8(%rsp),%xmm9
	subsd	%xmm9,%xmm7
	divsd	%xmm2,%xmm7
	STAROUT	0, \uoff, \foff, %xmm3
	STAROUT	8, \uoff, \foff, %xmm4
	STAROUT	16, \uoff, \foff, %xmm5
	STAROUT	24, \uoff, \foff, %xmm6
	STAROUT	32, \uoff, \foff, %xmm7
	.endm

	.macro HYB o
	movsd	256+\o(%rsp),%xmm0
	mulsd	%xmm2,%xmm0
	movsd	296+\o(%rsp),%xmm1
	mulsd	%xmm3,%xmm1
	subsd	%xmm1,%xmm0
	movsd	376+\o(%rsp),%xmm6
	subsd	336+\o(%rsp),%xmm6
	mulsd	%xmm5,%xmm6
	addsd	%xmm6,%xmm0
	divsd	%xmm4,%xmm0
	movsd	%xmm0,\o(%r15)
	.endm

	.macro WCELL d, r0, r1, r2, r3, r4
	movsd	\d+0(%rbp),\r0
	movsd	\d+8(%rbp),%xmm10
	movapd	\r0,\r1
	mulsd	%xmm10,\r1
	movsd	\d+16(%rbp),%xmm11
	movapd	\r0,\r2
	mulsd	%xmm11,\r2
	movsd	\d+24(%rbp),%xmm12
	movapd	\r0,\r3
	mulsd	%xmm12,\r3
	mulsd	%xmm10,%xmm10
	mulsd	%xmm11,%xmm11
	addsd	%xmm11,%xmm10
	mulsd	%xmm12,%xmm12
	addsd	%xmm12,%xmm10
	movsd	k_half(%rip),\r4
	mulsd	\r0,\r4
	mulsd	%xmm10,\r4
	addsd	\d+48(%rbp),\r4
	.endm

	.macro VADD o, ra, rb
	subsd	\rb,\ra
	mulsd	%xmm13,\ra
	addsd	\o(%r15),\ra
	movsd	\ra,\o(%r15)
	.endm

	.macro CLAMP off, slot
	movsd	\off(%rsp),%xmm0
	maxsd	\slot(%rsp),%xmm0
	movsd	%xmm0,\off(%rsp)
	.endm

# ---------------------------------------------------------------
# ftilde: rdi = cell j pointer, result xmm0
# ---------------------------------------------------------------
ftilde:
	movsd	88(%rdi),%xmm1
	subsd	-24(%rdi),%xmm1
	andpd	absmask(%rip),%xmm1
	movsd	144(%rdi),%xmm2
	subsd	-80(%rdi),%xmm2
	andpd	absmask(%rip),%xmm2
	maxsd	k_eta(%rip),%xmm2
	movapd	%xmm1,%xmm3
	divsd	%xmm2,%xmm3
	movsd	k_085(%rip),%xmm4
	movapd	%xmm4,%xmm5
	subsd	k_075(%rip),%xmm5
	subsd	%xmm3,%xmm4
	divsd	%xmm5,%xmm4
	minsd	k_one(%rip),%xmm4
	xorpd	%xmm6,%xmm6
	maxsd	%xmm6,%xmm4
	movsd	40(%rdi),%xmm5
	mulsd	32(%rdi),%xmm5
	divsd	%xmm5,%xmm1
	movsd	k_075(%rip),%xmm7
	subsd	%xmm1,%xmm7
	divsd	k_half(%rip),%xmm7
	minsd	k_one(%rip),%xmm7
	maxsd	%xmm4,%xmm7
	movsd	-48(%rdi),%xmm8
	ucomisd	64(%rdi),%xmm8
	ja	1f
	movsd	k_one(%rip),%xmm0
	ret
1:
	movapd	%xmm7,%xmm0
	ret

# flat: rdi = cell C pointer, result xmm0
flat:
	subq	$56,%rdi
	call	ftilde
	movapd	%xmm0,%xmm10
	addq	$56,%rdi
	call	ftilde
	minsd	%xmm0,%xmm10
	addq	$56,%rdi
	call	ftilde
	minsd	%xmm0,%xmm10
	subq	$112,%rdi
	movapd	%xmm10,%xmm0
	ret

# recon: rsi = cell pointer, rdx = plus out, rcx = minus out, xmm14 = f
recon:
	movl	$7,%r8d
1:
	movsd	-112(%rsi),%xmm0
	movsd	-56(%rsi),%xmm1
	movsd	(%rsi),%xmm2
	movsd	56(%rsi),%xmm3
	movsd	112(%rsi),%xmm4
	# beta1
	movapd	%xmm1,%xmm5
	addsd	%xmm5,%xmm5
	movapd	%xmm0,%xmm6
	subsd	%xmm5,%xmm6
	addsd	%xmm2,%xmm6
	addsd	%xmm5,%xmm5
	movapd	%xmm0,%xmm7
	subsd	%xmm5,%xmm7
	movapd	%xmm2,%xmm8
	mulsd	k_three(%rip),%xmm8
	addsd	%xmm8,%xmm7
	mulsd	%xmm6,%xmm6
	mulsd	k_1312(%rip),%xmm6
	mulsd	%xmm7,%xmm7
	mulsd	k_025(%rip),%xmm7
	addsd	%xmm7,%xmm6
	# beta2
	movapd	%xmm2,%xmm5
	addsd	%xmm5,%xmm5
	movapd	%xmm1,%xmm7
	subsd	%xmm5,%xmm7
	addsd	%xmm3,%xmm7
	mulsd	%xmm7,%xmm7
	mulsd	k_1312(%rip),%xmm7
	movapd	%xmm1,%xmm8
	subsd	%xmm3,%xmm8
	mulsd	%xmm8,%xmm8
	mulsd	k_025(%rip),%xmm8
	addsd	%xmm8,%xmm7
	# beta3
	movapd	%xmm3,%xmm5
	addsd	%xmm5,%xmm5
	movapd	%xmm2,%xmm8
	subsd	%xmm5,%xmm8
	addsd	%xmm4,%xmm8
	mulsd	%xmm8,%xmm8
	mulsd	k_1312(%rip),%xmm8
	movapd	%xmm2,%xmm9
	mulsd	k_three(%rip),%xmm9
	addsd	%xmm5,%xmm5
	subsd	%xmm5,%xmm9
	addsd	%xmm4,%xmm9
	mulsd	%xmm9,%xmm9
	mulsd	k_025(%rip),%xmm9
	addsd	%xmm9,%xmm8
	# tau5
	movapd	%xmm6,%xmm9
	subsd	%xmm8,%xmm9
	andpd	absmask(%rip),%xmm9
	movsd	k_eps36(%rip),%xmm13
	addsd	%xmm13,%xmm6
	addsd	%xmm13,%xmm7
	addsd	%xmm13,%xmm8
	movapd	%xmm9,%xmm10
	divsd	%xmm6,%xmm10
	movapd	%xmm9,%xmm11
	divsd	%xmm7,%xmm11
	divsd	%xmm8,%xmm9
	movapd	%xmm9,%xmm12
	movsd	k_one(%rip),%xmm13
	addsd	%xmm13,%xmm10
	addsd	%xmm13,%xmm11
	addsd	%xmm13,%xmm12
	# plus polynomials
	movapd	%xmm0,%xmm5
	mulsd	k_c13(%rip),%xmm5
	movapd	%xmm1,%xmm6
	mulsd	k_c76(%rip),%xmm6
	subsd	%xmm6,%xmm5
	movapd	%xmm2,%xmm6
	mulsd	k_c116(%rip),%xmm6
	addsd	%xmm6,%xmm5
	movapd	%xmm1,%xmm6
	mulsd	k_c16(%rip),%xmm6
	movapd	%xmm2,%xmm7
	mulsd	k_c56(%rip),%xmm7
	subsd	%xmm6,%xmm7
	movapd	%xmm3,%xmm6
	mulsd	k_c13(%rip),%xmm6
	addsd	%xmm6,%xmm7
	movapd	%xmm2,%xmm6
	mulsd	k_c13(%rip),%xmm6
	movapd	%xmm3,%xmm8
	mulsd	k_c56(%rip),%xmm8
	addsd	%xmm8,%xmm6
	movapd	%xmm4,%xmm8
	mulsd	k_c16(%rip),%xmm8
	subsd	%xmm8,%xmm6
	movapd	%xmm10,%xmm8
	mulsd	k_g01(%rip),%xmm8
	movapd	%xmm11,%xmm9
	mulsd	k_g06(%rip),%xmm9
	movapd	%xmm12,%xmm13
	mulsd	k_g03(%rip),%xmm13
	mulsd	%xmm8,%xmm5
	mulsd	%xmm9,%xmm7
	mulsd	%xmm13,%xmm6
	addsd	%xmm7,%xmm5
	addsd	%xmm6,%xmm5
	addsd	%xmm9,%xmm8
	addsd	%xmm13,%xmm8
	divsd	%xmm8,%xmm5
	mulsd	%xmm14,%xmm5
	movsd	k_one(%rip),%xmm6
	subsd	%xmm14,%xmm6
	mulsd	%xmm2,%xmm6
	addsd	%xmm6,%xmm5
	# minus polynomials
	movapd	%xmm1,%xmm6
	mulsd	k_c56(%rip),%xmm6
	movapd	%xmm0,%xmm7
	mulsd	k_c16(%rip),%xmm7
	subsd	%xmm7,%xmm6
	movapd	%xmm2,%xmm7
	mulsd	k_c13(%rip),%xmm7
	addsd	%xmm7,%xmm6
	movapd	%xmm1,%xmm7
	mulsd	k_c13(%rip),%xmm7
	movapd	%xmm2,%xmm8
	mulsd	k_c56(%rip),%xmm8
	addsd	%xmm8,%xmm7
	movapd	%xmm3,%xmm8
	mulsd	k_c16(%rip),%xmm8
	subsd	%xmm8,%xmm7
	movapd	%xmm2,%xmm8
	mulsd	k_c116(%rip),%xmm8
	movapd	%xmm3,%xmm9
	mulsd	k_c76(%rip),%xmm9
	subsd	%xmm9,%xmm8
	movapd	%xmm4,%xmm9
	mulsd	k_c13(%rip),%xmm9
	addsd	%xmm9,%xmm8
	movapd	%xmm10,%xmm9
	mulsd	k_g03(%rip),%xmm9
	mulsd	k_g06(%rip),%xmm11
	mulsd	k_g01(%rip),%xmm12
	mulsd	%xmm9,%xmm6
	mulsd	%xmm11,%xmm7
	mulsd	%xmm12,%xmm8
	addsd	%xmm7,%xmm6
	addsd	%xmm8,%xmm6
	addsd	%xmm11,%xmm9
	addsd	%xmm12,%xmm9
	divsd	%xmm9,%xmm6
	mulsd	%xmm14,%xmm6
	movsd	k_one(%rip),%xmm7
	subsd	%xmm14,%xmm7
	mulsd	%xmm2,%xmm7
	addsd	%xmm7,%xmm6
	# monotonicity check
	movapd	%xmm5,%xmm7
	subsd	%xmm2,%xmm7
	movapd	%xmm2,%xmm8
	subsd	%xmm6,%xmm8
	mulsd	%xmm8,%xmm7
	xorpd	%xmm9,%xmm9
	ucomisd	%xmm9,%xmm7
	ja	2f
	movapd	%xmm2,%xmm5
	movapd	%xmm2,%xmm6
2:
	movsd	%xmm5,(%rdx)
	movsd	%xmm6,(%rcx)
	addq	$8,%rsi
	addq	$8,%rdx
	addq	$8,%rcx
	decl	%r8d
	jnz	1b
	ret

# ---------------------------------------------------------------
# main function
# ---------------------------------------------------------------
spark_faceflux:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$424,%rsp
	movq	%rdi,%r12
	movq	%rsi,%r13
	movq	%rdx,%r14
	movq	%r8,%r15
	xorl	%ebx,%ebx
	testq	%rcx,%rcx
	setne	%bl
	movsd	%xmm0,168(%rsp)
	movsd	%xmm1,176(%rsp)
	movsd	%xmm2,184(%rsp)
	movsd	%xmm3,192(%rsp)

	leaq	168(%r13),%rdi
	call	flat
	movapd	%xmm0,%xmm14
	leaq	168(%r13),%rsi
	movq	%rsp,%rdx
	leaq	112(%rsp),%rcx
	call	recon

	leaq	224(%r13),%rbp
	xorl	%r11d,%r11d
.Lloop:
	movq	%rbp,%rdi
	call	flat
	movapd	%xmm0,%xmm14
	movq	%rbp,%rsi
	leaq	112(%rsp),%rdx
	leaq	56(%rsp),%rcx
	call	recon

	CLAMP	0, 176
	CLAMP	32, 184
	CLAMP	56, 176
	CLAMP	88, 184

	movq	(%r14),%rax
	orq	8(%r14),%rax
	setne	%al
	movzbl	%al,%eax
	andl	%ebx,%eax
	movl	%eax,%r10d

	# zero-flux check
	movsd	0(%rsp),%xmm0
	movhpd	56(%rsp),%xmm0
	movsd	32(%rsp),%xmm1
	movhpd	88(%rsp),%xmm1
	movsd	168(%rsp),%xmm2
	unpcklpd %xmm2,%xmm2
	xorpd	%xmm3,%xmm3
	movapd	%xmm0,%xmm4
	cmpltpd	%xmm2,%xmm4
	movapd	%xmm3,%xmm5
	cmpltpd	%xmm0,%xmm5
	andpd	%xmm5,%xmm4
	movapd	%xmm1,%xmm6
	cmpltpd	%xmm2,%xmm6
	movapd	%xmm3,%xmm7
	cmpltpd	%xmm1,%xmm7
	andpd	%xmm7,%xmm6
	orpd	%xmm6,%xmm4
	movmskpd %xmm4,%eax
	testl	%eax,%eax
	jnz	.Lzero

	FU	0, 256, 336, 200
	FU	56, 296, 376, 208

	movsd	40(%rsp),%xmm0
	mulsd	32(%rsp),%xmm0
	divsd	0(%rsp),%xmm0
	sqrtsd	%xmm0,%xmm0
	movsd	96(%rsp),%xmm1
	mulsd	88(%rsp),%xmm1
	divsd	56(%rsp),%xmm1
	sqrtsd	%xmm1,%xmm1
	movsd	8(%rsp),%xmm2
	subsd	%xmm0,%xmm2
	movsd	64(%rsp),%xmm3
	subsd	%xmm1,%xmm3
	minsd	%xmm3,%xmm2
	movsd	%xmm2,216(%rsp)
	movsd	8(%rsp),%xmm2
	addsd	%xmm0,%xmm2
	movsd	64(%rsp),%xmm3
	addsd	%xmm1,%xmm3
	maxsd	%xmm3,%xmm2
	movsd	%xmm2,224(%rsp)

	testl	%r10d,%r10d
	jnz	.Lhyb

	# HLLC
	movsd	216(%rsp),%xmm0
	xorpd	%xmm1,%xmm1
	ucomisd	%xmm1,%xmm0
	jae	.LcopyFL
	movsd	216(%rsp),%xmm2
	subsd	8(%rsp),%xmm2
	movsd	224(%rsp),%xmm3
	subsd	64(%rsp),%xmm3
	movsd	56(%rsp),%xmm4
	mulsd	64(%rsp),%xmm4
	mulsd	%xmm3,%xmm4
	movsd	0(%rsp),%xmm5
	mulsd	8(%rsp),%xmm5
	mulsd	%xmm2,%xmm5
	subsd	%xmm5,%xmm4
	addsd	32(%rsp),%xmm4
	subsd	88(%rsp),%xmm4
	movsd	56(%rsp),%xmm6
	mulsd	%xmm3,%xmm6
	movsd	0(%rsp),%xmm7
	mulsd	%xmm2,%xmm7
	subsd	%xmm7,%xmm6
	divsd	%xmm6,%xmm4
	movsd	%xmm4,232(%rsp)
	movsd	0(%rsp),%xmm5
	mulsd	%xmm2,%xmm5
	movapd	%xmm4,%xmm6
	subsd	8(%rsp),%xmm6
	mulsd	%xmm6,%xmm5
	addsd	32(%rsp),%xmm5
	movsd	%xmm5,240(%rsp)
	xorpd	%xmm1,%xmm1
	ucomisd	%xmm1,%xmm4
	jb	.Lright
	HLLCSIDE 0, 256, 336, 200, 216
	jmp	.Ldone
.Lright:
	movsd	224(%rsp),%xmm0
	xorpd	%xmm1,%xmm1
	ucomisd	%xmm1,%xmm0
	jb	.LcopyFR
	HLLCSIDE 56, 296, 376, 208, 224
	jmp	.Ldone

.Lhyb:
	movsd	216(%rsp),%xmm0
	xorpd	%xmm1,%xmm1
	ucomisd	%xmm1,%xmm0
	ja	.LcopyFL
	movsd	224(%rsp),%xmm0
	ucomisd	%xmm1,%xmm0
	jb	.LcopyFR
	movsd	224(%rsp),%xmm2
	movsd	216(%rsp),%xmm3
	movapd	%xmm2,%xmm4
	subsd	%xmm3,%xmm4
	movapd	%xmm2,%xmm5
	mulsd	%xmm3,%xmm5
	HYB	0
	HYB	8
	HYB	16
	HYB	24
	HYB	32
	jmp	.Ldone

.LcopyFL:
	COPY5	256
	jmp	.Ldone
.LcopyFR:
	COPY5	296
	jmp	.Ldone
.Lzero:
	xorpd	%xmm0,%xmm0
	movups	%xmm0,(%r15)
	movups	%xmm0,16(%r15)
	movsd	%xmm0,32(%r15)

.Ldone:
	# artificial viscosity
	WCELL	-56, %xmm0, %xmm1, %xmm2, %xmm3, %xmm4
	WCELL	0, %xmm5, %xmm6, %xmm7, %xmm8, %xmm9
	movsd	-48(%rbp),%xmm13
	subsd	8(%rbp),%xmm13
	xorpd	%xmm15,%xmm15
	maxsd	%xmm15,%xmm13
	mulsd	192(%rsp),%xmm13
	VADD	0, %xmm0, %xmm5
	VADD	8, %xmm1, %xmm6
	VADD	16, %xmm2, %xmm7
	VADD	24, %xmm3, %xmm8
	VADD	32, %xmm4, %xmm9

	# shift new plus state into left buffer
	movups	112(%rsp),%xmm0
	movups	128(%rsp),%xmm1
	movups	144(%rsp),%xmm2
	movsd	160(%rsp),%xmm3
	movups	%xmm0,0(%rsp)
	movups	%xmm1,16(%rsp)
	movups	%xmm2,32(%rsp)
	movsd	%xmm3,48(%rsp)

	addq	$56,%rbp
	addq	$40,%r15
	addq	$8,%r14
	incq	%r11
	cmpq	%r12,%r11
	jbe	.Lloop

	addq	$424,%rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	spark_faceflux, .-spark_faceflux

	.section .rodata
	.align 16
absmask:
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
	.align 8
k_eta:	.double 1e-99
k_085:	.double 0.85
k_075:	.double 0.75
k_one:	.double 1.0
k_half:	.double 0.5
k_c13:	.double 0.33333333333333331
k_c76:	.double 1.1666666666666667
k_c116:	.double 1.8333333333333333
k_c16:	.double 0.16666666666666666
k_c56:	.double 0.83333333333333337
k_1312:	.double 1.0833333333333333
k_025:	.double 0.25
k_three: .double 3.0
k_g01:	.double 0.1
k_g06:	.double 0.6
k_g03:	.double 0.3
k_eps36: .double 1e-36

	.section .note.GNU-stack,"",@progbits
