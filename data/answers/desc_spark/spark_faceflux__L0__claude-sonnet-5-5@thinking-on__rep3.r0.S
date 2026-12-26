	.text
	.globl spark_faceflux
	.type spark_faceflux, @function

# Stack frame layout (offsets from %rsp):
#   0 tiny, 8 smalldens, 16 smallpres, 24 cvisc, 32 f
#   40 prevp[7], 96 qm[7], 152 qp[7]
#   208 UL, 248 UR, 288 FL, 328 FR, 368 US
#   408 13/12, 416 2/6, 424 7/6, 432 11/6, 440 5/6, 448 1/6

	.macro CHK off
	movsd	\off(%rsp), %xmm0
	movsd	0(%rsp), %xmm1
	ucomisd	%xmm0, %xmm1
	jbe	9f
	xorpd	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm0
	ja	.Lzeroflux
9:
	.endm

	.macro STATE B, U, FO
	movsd	\B+8(%rsp), %xmm0
	movsd	\B+16(%rsp), %xmm1
	movsd	\B+24(%rsp), %xmm2
	movsd	\B(%rsp), %xmm3
	movapd	%xmm0, %xmm4
	mulsd	%xmm0, %xmm4
	movapd	%xmm1, %xmm5
	mulsd	%xmm1, %xmm5
	addsd	%xmm5, %xmm4
	movapd	%xmm2, %xmm5
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm4
	movsd	%xmm3, \U(%rsp)
	movapd	%xmm3, %xmm5
	mulsd	%xmm0, %xmm5
	movsd	%xmm5, \U+8(%rsp)
	movapd	%xmm3, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, \U+16(%rsp)
	movapd	%xmm3, %xmm5
	mulsd	%xmm2, %xmm5
	movsd	%xmm5, \U+24(%rsp)
	movsd	.Lhalf(%rip), %xmm5
	mulsd	%xmm3, %xmm5
	mulsd	%xmm4, %xmm5
	addsd	\B+48(%rsp), %xmm5
	movsd	%xmm5, \U+32(%rsp)
	movapd	%xmm3, %xmm6
	mulsd	%xmm0, %xmm6
	movsd	%xmm6, \FO(%rsp)
	movapd	%xmm6, %xmm7
	mulsd	%xmm0, %xmm7
	addsd	\B+32(%rsp), %xmm7
	movsd	%xmm7, \FO+8(%rsp)
	movapd	%xmm6, %xmm7
	mulsd	%xmm1, %xmm7
	movsd	%xmm7, \FO+16(%rsp)
	movapd	%xmm6, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, \FO+24(%rsp)
	addsd	\B+32(%rsp), %xmm5
	mulsd	%xmm0, %xmm5
	movsd	%xmm5, \FO+32(%rsp)
	.endm

	.macro CPF X
	movsd	\X(%rsp), %xmm0
	movsd	%xmm0, (%r8)
	movsd	\X+8(%rsp), %xmm0
	movsd	%xmm0, 8(%r8)
	movsd	\X+16(%rsp), %xmm0
	movsd	%xmm0, 16(%r8)
	movsd	\X+24(%rsp), %xmm0
	movsd	%xmm0, 24(%r8)
	movsd	\X+32(%rsp), %xmm0
	movsd	%xmm0, 32(%r8)
	.endm

spark_faceflux:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$488, %rsp
	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15
	movq	%r8, %rbx
	movsd	%xmm0, 0(%rsp)
	movsd	%xmm1, 8(%rsp)
	movsd	%xmm2, 16(%rsp)
	movsd	%xmm3, 24(%rsp)
	movsd	.L13(%rip), %xmm0
	divsd	.L12(%rip), %xmm0
	movsd	%xmm0, 408(%rsp)
	movsd	.Ltwo(%rip), %xmm0
	divsd	.L6(%rip), %xmm0
	movsd	%xmm0, 416(%rsp)
	movsd	.L7(%rip), %xmm0
	divsd	.L6(%rip), %xmm0
	movsd	%xmm0, 424(%rsp)
	movsd	.L11(%rip), %xmm0
	divsd	.L6(%rip), %xmm0
	movsd	%xmm0, 432(%rsp)
	movsd	.L5(%rip), %xmm0
	divsd	.L6(%rip), %xmm0
	movsd	%xmm0, 440(%rsp)
	movsd	.Lone(%rip), %xmm0
	divsd	.L6(%rip), %xmm0
	movsd	%xmm0, 448(%rsp)
	movq	$-1, %rbp

.Lloop:
	cmpq	%r12, %rbp
	jg	.Ldone

	# ---------- flattening ----------
	leaq	3(%rbp), %rax
	imulq	$56, %rax, %rax
	addq	%r13, %rax
	movsd	.Lone(%rip), %xmm7
	movl	$3, %ecx
.Lfl:
	movsd	88(%rax), %xmm0
	subsd	-24(%rax), %xmm0
	movsd	144(%rax), %xmm1
	subsd	-80(%rax), %xmm1
	movsd	.Labs(%rip), %xmm6
	andpd	%xmm6, %xmm0
	andpd	%xmm6, %xmm1
	maxsd	.L1e99(%rip), %xmm1
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	movsd	40(%rax), %xmm3
	mulsd	32(%rax), %xmm3
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4
	movsd	.L085(%rip), %xmm5
	movapd	%xmm5, %xmm6
	subsd	%xmm2, %xmm5
	subsd	.L075(%rip), %xmm6
	divsd	%xmm6, %xmm5
	minsd	.Lone(%rip), %xmm5
	xorpd	%xmm6, %xmm6
	maxsd	%xmm6, %xmm5
	movsd	64(%rax), %xmm6
	movsd	-48(%rax), %xmm3
	ucomisd	%xmm6, %xmm3
	ja	.Lfshock
	movsd	.Lone(%rip), %xmm5
	jmp	.Lfmin
.Lfshock:
	movsd	.L075(%rip), %xmm3
	subsd	%xmm4, %xmm3
	divsd	.Lhalf(%rip), %xmm3
	minsd	.Lone(%rip), %xmm3
	maxsd	%xmm3, %xmm5
.Lfmin:
	minsd	%xmm5, %xmm7
	addq	$56, %rax
	decl	%ecx
	jnz	.Lfl
	movsd	%xmm7, 32(%rsp)

	# ---------- reconstruct ----------
	leaq	4(%rbp), %rax
	imulq	$56, %rax, %rax
	addq	%r13, %rax
	xorl	%ecx, %ecx
.Lrec:
	movsd	-112(%rax,%rcx,8), %xmm0
	movsd	-56(%rax,%rcx,8), %xmm1
	movsd	0(%rax,%rcx,8), %xmm2
	movsd	56(%rax,%rcx,8), %xmm3
	movsd	112(%rax,%rcx,8), %xmm4
	# b1
	movapd	%xmm1, %xmm5
	mulsd	.Ltwo(%rip), %xmm5
	movapd	%xmm0, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm2, %xmm6
	movapd	%xmm1, %xmm5
	mulsd	.Lfour(%rip), %xmm5
	movapd	%xmm0, %xmm7
	subsd	%xmm5, %xmm7
	movapd	%xmm2, %xmm5
	mulsd	.Lthree(%rip), %xmm5
	addsd	%xmm5, %xmm7
	mulsd	%xmm6, %xmm6
	mulsd	408(%rsp), %xmm6
	mulsd	%xmm7, %xmm7
	mulsd	.Lq(%rip), %xmm7
	addsd	%xmm7, %xmm6
	# b2
	movapd	%xmm2, %xmm5
	mulsd	.Ltwo(%rip), %xmm5
	movapd	%xmm1, %xmm8
	subsd	%xmm5, %xmm8
	addsd	%xmm3, %xmm8
	movapd	%xmm1, %xmm7
	subsd	%xmm3, %xmm7
	mulsd	%xmm8, %xmm8
	mulsd	408(%rsp), %xmm8
	mulsd	%xmm7, %xmm7
	mulsd	.Lq(%rip), %xmm7
	addsd	%xmm7, %xmm8
	# b3
	movapd	%xmm3, %xmm5
	mulsd	.Ltwo(%rip), %xmm5
	movapd	%xmm2, %xmm9
	subsd	%xmm5, %xmm9
	addsd	%xmm4, %xmm9
	movapd	%xmm2, %xmm7
	mulsd	.Lthree(%rip), %xmm7
	movapd	%xmm3, %xmm5
	mulsd	.Lfour(%rip), %xmm5
	subsd	%xmm5, %xmm7
	addsd	%xmm4, %xmm7
	mulsd	%xmm9, %xmm9
	mulsd	408(%rsp), %xmm9
	mulsd	%xmm7, %xmm7
	mulsd	.Lq(%rip), %xmm7
	addsd	%xmm7, %xmm9
	# tau
	movapd	%xmm6, %xmm10
	subsd	%xmm9, %xmm10
	movsd	.Labs(%rip), %xmm5
	andpd	%xmm5, %xmm10
	movapd	%xmm6, %xmm11
	addsd	.Leps(%rip), %xmm11
	movapd	%xmm10, %xmm6
	divsd	%xmm11, %xmm6
	addsd	.Lone(%rip), %xmm6
	movapd	%xmm8, %xmm11
	addsd	.Leps(%rip), %xmm11
	movapd	%xmm10, %xmm8
	divsd	%xmm11, %xmm8
	addsd	.Lone(%rip), %xmm8
	movapd	%xmm9, %xmm11
	addsd	.Leps(%rip), %xmm11
	movapd	%xmm10, %xmm9
	divsd	%xmm11, %xmm9
	addsd	.Lone(%rip), %xmm9
	# up
	movsd	.L01(%rip), %xmm10
	mulsd	%xmm6, %xmm10
	movsd	.L06(%rip), %xmm11
	mulsd	%xmm8, %xmm11
	movsd	.L03(%rip), %xmm12
	mulsd	%xmm9, %xmm12
	movapd	%xmm10, %xmm13
	addsd	%xmm11, %xmm13
	addsd	%xmm12, %xmm13
	movsd	.Lone(%rip), %xmm14
	divsd	%xmm13, %xmm14
	mulsd	%xmm14, %xmm10
	mulsd	%xmm14, %xmm11
	mulsd	%xmm14, %xmm12
	movsd	416(%rsp), %xmm13
	mulsd	%xmm0, %xmm13
	movsd	424(%rsp), %xmm5
	mulsd	%xmm1, %xmm5
	subsd	%xmm5, %xmm13
	movsd	432(%rsp), %xmm5
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm13
	mulsd	%xmm13, %xmm10
	movsd	440(%rsp), %xmm13
	mulsd	%xmm2, %xmm13
	movsd	448(%rsp), %xmm5
	mulsd	%xmm1, %xmm5
	subsd	%xmm5, %xmm13
	movsd	416(%rsp), %xmm5
	mulsd	%xmm3, %xmm5
	addsd	%xmm5, %xmm13
	mulsd	%xmm13, %xmm11
	movsd	416(%rsp), %xmm13
	mulsd	%xmm2, %xmm13
	movsd	440(%rsp), %xmm5
	mulsd	%xmm3, %xmm5
	addsd	%xmm5, %xmm13
	movsd	448(%rsp), %xmm5
	mulsd	%xmm4, %xmm5
	subsd	%xmm5, %xmm13
	mulsd	%xmm13, %xmm12
	addsd	%xmm11, %xmm10
	addsd	%xmm12, %xmm10
	movsd	32(%rsp), %xmm5
	mulsd	%xmm5, %xmm10
	movsd	.Lone(%rip), %xmm13
	subsd	%xmm5, %xmm13
	mulsd	%xmm2, %xmm13
	addsd	%xmm13, %xmm10
	# um
	movsd	.L03(%rip), %xmm11
	mulsd	%xmm6, %xmm11
	movsd	.L06(%rip), %xmm12
	mulsd	%xmm8, %xmm12
	movsd	.L01(%rip), %xmm13
	mulsd	%xmm9, %xmm13
	movapd	%xmm11, %xmm14
	addsd	%xmm12, %xmm14
	addsd	%xmm13, %xmm14
	movsd	.Lone(%rip), %xmm15
	divsd	%xmm14, %xmm15
	mulsd	%xmm15, %xmm11
	mulsd	%xmm15, %xmm12
	mulsd	%xmm15, %xmm13
	movsd	440(%rsp), %xmm14
	mulsd	%xmm1, %xmm14
	movsd	448(%rsp), %xmm5
	mulsd	%xmm0, %xmm5
	subsd	%xmm5, %xmm14
	movsd	416(%rsp), %xmm5
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm14
	mulsd	%xmm14, %xmm11
	movsd	416(%rsp), %xmm14
	mulsd	%xmm1, %xmm14
	movsd	440(%rsp), %xmm5
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm14
	movsd	448(%rsp), %xmm5
	mulsd	%xmm3, %xmm5
	subsd	%xmm5, %xmm14
	mulsd	%xmm14, %xmm12
	movsd	432(%rsp), %xmm14
	mulsd	%xmm2, %xmm14
	movsd	424(%rsp), %xmm5
	mulsd	%xmm3, %xmm5
	subsd	%xmm5, %xmm14
	movsd	416(%rsp), %xmm5
	mulsd	%xmm4, %xmm5
	addsd	%xmm5, %xmm14
	mulsd	%xmm14, %xmm13
	addsd	%xmm12, %xmm11
	addsd	%xmm13, %xmm11
	movsd	32(%rsp), %xmm5
	mulsd	%xmm5, %xmm11
	movsd	.Lone(%rip), %xmm14
	subsd	%xmm5, %xmm14
	mulsd	%xmm2, %xmm14
	addsd	%xmm14, %xmm11
	# monotonicity
	movapd	%xmm10, %xmm5
	subsd	%xmm2, %xmm5
	movapd	%xmm2, %xmm6
	subsd	%xmm11, %xmm6
	mulsd	%xmm6, %xmm5
	xorpd	%xmm7, %xmm7
	ucomisd	%xmm5, %xmm7
	jb	.Lnomono
	movapd	%xmm2, %xmm10
	movapd	%xmm2, %xmm11
.Lnomono:
	movsd	%xmm10, 152(%rsp,%rcx,8)
	movsd	%xmm11, 96(%rsp,%rcx,8)
	incq	%rcx
	cmpq	$7, %rcx
	jne	.Lrec
	movsd	8(%rsp), %xmm1
	movsd	16(%rsp), %xmm2
	movsd	152(%rsp), %xmm0
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, 152(%rsp)
	movsd	184(%rsp), %xmm0
	maxsd	%xmm2, %xmm0
	movsd	%xmm0, 184(%rsp)
	movsd	96(%rsp), %xmm0
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, 96(%rsp)
	movsd	128(%rsp), %xmm0
	maxsd	%xmm2, %xmm0
	movsd	%xmm0, 128(%rsp)

	testq	%rbp, %rbp
	js	.Lcopy

	# ---------- riemann ----------
	leaq	(%rbp,%rbp,4), %r8
	leaq	(%rbx,%r8,8), %r8
	xorl	%r9d, %r9d
	testq	%r15, %r15
	jz	1f
	movq	(%r14,%rbp,8), %r10
	orq	8(%r14,%rbp,8), %r10
	jz	1f
	movl	$1, %r9d
1:
	CHK	40
	CHK	96
	CHK	72
	CHK	128
	# speeds
	movsd	80(%rsp), %xmm0
	mulsd	72(%rsp), %xmm0
	divsd	40(%rsp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	136(%rsp), %xmm1
	mulsd	128(%rsp), %xmm1
	divsd	96(%rsp), %xmm1
	sqrtsd	%xmm1, %xmm1
	movsd	48(%rsp), %xmm8
	subsd	%xmm0, %xmm8
	movsd	104(%rsp), %xmm10
	subsd	%xmm1, %xmm10
	minsd	%xmm10, %xmm8
	movsd	48(%rsp), %xmm9
	addsd	%xmm0, %xmm9
	movsd	104(%rsp), %xmm10
	addsd	%xmm1, %xmm10
	maxsd	%xmm10, %xmm9
	STATE	40, 208, 288
	STATE	96, 248, 328
	testl	%r9d, %r9d
	jnz	.Lhll
	# HLLC
	xorpd	%xmm0, %xmm0
	ucomisd	%xmm0, %xmm8
	jae	.Lretfl
	movapd	%xmm9, %xmm12
	subsd	104(%rsp), %xmm12
	movapd	%xmm8, %xmm13
	subsd	48(%rsp), %xmm13
	movsd	96(%rsp), %xmm0
	movapd	%xmm0, %xmm1
	mulsd	104(%rsp), %xmm0
	mulsd	%xmm12, %xmm0
	movsd	40(%rsp), %xmm2
	movapd	%xmm2, %xmm3
	mulsd	48(%rsp), %xmm2
	mulsd	%xmm13, %xmm2
	subsd	%xmm2, %xmm0
	addsd	72(%rsp), %xmm0
	subsd	128(%rsp), %xmm0
	mulsd	%xmm12, %xmm1
	mulsd	%xmm13, %xmm3
	subsd	%xmm3, %xmm1
	divsd	%xmm1, %xmm0
	movapd	%xmm0, %xmm14
	movsd	40(%rsp), %xmm15
	mulsd	%xmm13, %xmm15
	movapd	%xmm14, %xmm0
	subsd	48(%rsp), %xmm0
	mulsd	%xmm0, %xmm15
	addsd	72(%rsp), %xmm15
	xorpd	%xmm0, %xmm0
	ucomisd	%xmm0, %xmm14
	jae	.Lleft
	ucomisd	%xmm0, %xmm9
	jb	.Lretfr
	# right star
	movapd	%xmm9, %xmm1
	subsd	%xmm14, %xmm1
	movsd	248(%rsp), %xmm2
	mulsd	%xmm12, %xmm2
	divsd	%xmm1, %xmm2
	movsd	%xmm2, 368(%rsp)
	movapd	%xmm2, %xmm3
	mulsd	%xmm14, %xmm3
	movsd	%xmm3, 376(%rsp)
	movsd	264(%rsp), %xmm2
	mulsd	%xmm12, %xmm2
	divsd	%xmm1, %xmm2
	movsd	%xmm2, 384(%rsp)
	movsd	272(%rsp), %xmm2
	mulsd	%xmm12, %xmm2
	divsd	%xmm1, %xmm2
	movsd	%xmm2, 392(%rsp)
	movsd	280(%rsp), %xmm2
	mulsd	%xmm12, %xmm2
	divsd	%xmm1, %xmm2
	movapd	%xmm15, %xmm3
	mulsd	%xmm14, %xmm3
	movsd	128(%rsp), %xmm4
	mulsd	104(%rsp), %xmm4
	subsd	%xmm4, %xmm3
	divsd	%xmm1, %xmm3
	addsd	%xmm3, %xmm2
	movsd	%xmm2, 400(%rsp)
	movapd	%xmm9, %xmm0
	leaq	248(%rsp), %r9
	leaq	328(%rsp), %r10
	jmp	.Lstar
.Lleft:
	movapd	%xmm8, %xmm1
	subsd	%xmm14, %xmm1
	movsd	208(%rsp), %xmm2
	mulsd	%xmm13, %xmm2
	divsd	%xmm1, %xmm2
	movsd	%xmm2, 368(%rsp)
	movapd	%xmm2, %xmm3
	mulsd	%xmm14, %xmm3
	movsd	%xmm3, 376(%rsp)
	movsd	224(%rsp), %xmm2
	mulsd	%xmm13, %xmm2
	divsd	%xmm1, %xmm2
	movsd	%xmm2, 384(%rsp)
	movsd	232(%rsp), %xmm2
	mulsd	%xmm13, %xmm2
	divsd	%xmm1, %xmm2
	movsd	%xmm2, 392(%rsp)
	movsd	240(%rsp), %xmm2
	mulsd	%xmm13, %xmm2
	divsd	%xmm1, %xmm2
	movapd	%xmm15, %xmm3
	mulsd	%xmm14, %xmm3
	movsd	72(%rsp), %xmm4
	mulsd	48(%rsp), %xmm4
	subsd	%xmm4, %xmm3
	divsd	%xmm1, %xmm3
	addsd	%xmm3, %xmm2
	movsd	%xmm2, 400(%rsp)
	movapd	%xmm8, %xmm0
	leaq	208(%rsp), %r9
	leaq	288(%rsp), %r10
.Lstar:
	xorl	%esi, %esi
.Lstl:
	movsd	368(%rsp,%rsi,8), %xmm1
	subsd	(%r9,%rsi,8), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	(%r10,%rsi,8), %xmm1
	movsd	%xmm1, (%r8,%rsi,8)
	incq	%rsi
	cmpq	$5, %rsi
	jne	.Lstl
	jmp	.Lvisc
.Lretfl:
	CPF	288
	jmp	.Lvisc
.Lretfr:
	CPF	328
	jmp	.Lvisc
.Lhll:
	xorpd	%xmm0, %xmm0
	ucomisd	%xmm0, %xmm8
	ja	.Lretfl
	ucomisd	%xmm9, %xmm0
	ja	.Lretfr
	movapd	%xmm9, %xmm10
	mulsd	%xmm8, %xmm10
	movapd	%xmm9, %xmm11
	subsd	%xmm8, %xmm11
	xorl	%esi, %esi
.Lhl:
	movapd	%xmm9, %xmm0
	mulsd	288(%rsp,%rsi,8), %xmm0
	movapd	%xmm8, %xmm1
	mulsd	328(%rsp,%rsi,8), %xmm1
	subsd	%xmm1, %xmm0
	movsd	248(%rsp,%rsi,8), %xmm2
	subsd	208(%rsp,%rsi,8), %xmm2
	mulsd	%xmm10, %xmm2
	addsd	%xmm2, %xmm0
	divsd	%xmm11, %xmm0
	movsd	%xmm0, (%r8,%rsi,8)
	incq	%rsi
	cmpq	$5, %rsi
	jne	.Lhl
	jmp	.Lvisc
.Lzeroflux:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, (%r8)
	movsd	%xmm0, 8(%r8)
	movsd	%xmm0, 16(%r8)
	movsd	%xmm0, 24(%r8)
	movsd	%xmm0, 32(%r8)

	# ---------- viscosity ----------
.Lvisc:
	leaq	3(%rbp), %rsi
	imulq	$56, %rsi, %rsi
	addq	%r13, %rsi
	movsd	8(%rsi), %xmm0
	subsd	64(%rsi), %xmm0
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	movsd	24(%rsp), %xmm3
	mulsd	%xmm0, %xmm3
	movsd	8(%rsi), %xmm6
	mulsd	%xmm6, %xmm6
	movsd	16(%rsi), %xmm7
	mulsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm6
	movsd	24(%rsi), %xmm7
	mulsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm6
	movsd	0(%rsi), %xmm4
	mulsd	.Lhalf(%rip), %xmm4
	mulsd	%xmm6, %xmm4
	addsd	48(%rsi), %xmm4
	movsd	64(%rsi), %xmm6
	mulsd	%xmm6, %xmm6
	movsd	72(%rsi), %xmm7
	mulsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm6
	movsd	80(%rsi), %xmm7
	mulsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm6
	movsd	56(%rsi), %xmm5
	mulsd	.Lhalf(%rip), %xmm5
	mulsd	%xmm6, %xmm5
	addsd	104(%rsi), %xmm5
	movsd	0(%rsi), %xmm0
	subsd	56(%rsi), %xmm0
	mulsd	%xmm3, %xmm0
	addsd	(%r8), %xmm0
	movsd	%xmm0, (%r8)
	movsd	0(%rsi), %xmm0
	mulsd	8(%rsi), %xmm0
	movsd	56(%rsi), %xmm1
	mulsd	64(%rsi), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	%xmm3, %xmm0
	addsd	8(%r8), %xmm0
	movsd	%xmm0, 8(%r8)
	movsd	0(%rsi), %xmm0
	mulsd	16(%rsi), %xmm0
	movsd	56(%rsi), %xmm1
	mulsd	72(%rsi), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	%xmm3, %xmm0
	addsd	16(%r8), %xmm0
	movsd	%xmm0, 16(%r8)
	movsd	0(%rsi), %xmm0
	mulsd	24(%rsi), %xmm0
	movsd	56(%rsi), %xmm1
	mulsd	80(%rsi), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	%xmm3, %xmm0
	addsd	24(%r8), %xmm0
	movsd	%xmm0, 24(%r8)
	subsd	%xmm5, %xmm4
	mulsd	%xmm3, %xmm4
	addsd	32(%r8), %xmm4
	movsd	%xmm4, 32(%r8)

.Lcopy:
	xorl	%ecx, %ecx
.Lcp:
	movsd	152(%rsp,%rcx,8), %xmm0
	movsd	%xmm0, 40(%rsp,%rcx,8)
	incq	%rcx
	cmpq	$7, %rcx
	jne	.Lcp
	incq	%rbp
	jmp	.Lloop

.Ldone:
	addq	$488, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size spark_faceflux, .-spark_faceflux

	.section .rodata
	.balign 8
.Lone:	.double 1.0
.Lhalf:	.double 0.5
.Lq:	.double 0.25
.Ltwo:	.double 2.0
.Lthree:.double 3.0
.Lfour:	.double 4.0
.L5:	.double 5.0
.L6:	.double 6.0
.L7:	.double 7.0
.L11:	.double 11.0
.L12:	.double 12.0
.L13:	.double 13.0
.L01:	.quad 0x3FB999999999999A
.L06:	.quad 0x3FE3333333333333
.L03:	.quad 0x3FD3333333333333
.L085:	.quad 0x3FEB333333333333
.L075:	.quad 0x3FE8000000000000
.Labs:	.quad 0x7FFFFFFFFFFFFFFF
.Leps:	.double 1e-36
.L1e99:	.double 1e-99
	.section .note.GNU-stack,"",@progbits
