	.text
	.globl	spark_faceflux
	.type	spark_faceflux,@function
spark_faceflux:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$504, %rsp
	movq	%rdi, %rbx
	movq	%rsi, %r12
	movq	%rdx, %r13
	movq	%rcx, %r14
	movq	%r8, %r15
	movsd	%xmm0, 192(%rsp)
	movsd	%xmm1, 200(%rsp)
	movsd	%xmm2, 208(%rsp)
	movsd	%xmm3, 216(%rsp)
	movsd	.Lc13(%rip), %xmm0
	divsd	.Lc12(%rip), %xmm0
	movsd	%xmm0, 448(%rsp)
	movsd	.Lc2(%rip), %xmm0
	divsd	.Lc6(%rip), %xmm0
	movsd	%xmm0, 456(%rsp)
	movsd	.Lcm7(%rip), %xmm0
	divsd	.Lc6(%rip), %xmm0
	movsd	%xmm0, 464(%rsp)
	movsd	.Lc11(%rip), %xmm0
	divsd	.Lc6(%rip), %xmm0
	movsd	%xmm0, 472(%rsp)
	movsd	.Lcm1(%rip), %xmm0
	divsd	.Lc6(%rip), %xmm0
	movsd	%xmm0, 480(%rsp)
	movsd	.Lc5(%rip), %xmm0
	divsd	.Lc6(%rip), %xmm0
	movsd	%xmm0, 488(%rsp)
	movsd	.L085(%rip), %xmm0
	subsd	.L075(%rip), %xmm0
	movsd	%xmm0, 232(%rsp)

	movq	$-1, %rbp
.Lcloop:
	cmpq	%rbx, %rbp
	jg	.Ldone

	leaq	4(%rbp), %rax
	imulq	$56, %rax, %rax
	leaq	(%r12,%rax), %rsi
	leaq	-56(%rsi), %rdx
	movl	$3, %ecx
	movsd	.Lone(%rip), %xmm15
.Lfl:
	movsd	88(%rdx), %xmm0
	subsd	-24(%rdx), %xmm0
	movsd	144(%rdx), %xmm1
	subsd	-80(%rdx), %xmm1
	andpd	.Labsmask(%rip), %xmm0
	andpd	.Labsmask(%rip), %xmm1
	maxsd	.Leps99(%rip), %xmm1
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	movsd	40(%rdx), %xmm3
	mulsd	32(%rdx), %xmm3
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4
	movsd	.L085(%rip), %xmm5
	subsd	%xmm2, %xmm5
	divsd	232(%rsp), %xmm5
	minsd	.Lone(%rip), %xmm5
	xorpd	%xmm6, %xmm6
	maxsd	%xmm6, %xmm5
	movsd	-48(%rdx), %xmm6
	ucomisd	64(%rdx), %xmm6
	ja	.Lflc
	movsd	.Lone(%rip), %xmm5
	jmp	.Lflm
.Lflc:
	movsd	.L075(%rip), %xmm7
	subsd	%xmm4, %xmm7
	divsd	.Lhalf(%rip), %xmm7
	minsd	.Lone(%rip), %xmm7
	maxsd	%xmm7, %xmm5
.Lflm:
	minsd	%xmm5, %xmm15
	addq	$56, %rdx
	decl	%ecx
	jnz	.Lfl
	movsd	%xmm15, 224(%rsp)

	xorl	%eax, %eax
.Lrc:
	movsd	-112(%rsi,%rax), %xmm0
	movsd	-56(%rsi,%rax), %xmm1
	movsd	(%rsi,%rax), %xmm2
	movsd	56(%rsi,%rax), %xmm3
	movsd	112(%rsi,%rax), %xmm4
	# b1
	movapd	%xmm1, %xmm8
	addsd	%xmm8, %xmm8
	movapd	%xmm0, %xmm9
	subsd	%xmm8, %xmm9
	addsd	%xmm2, %xmm9
	movapd	%xmm1, %xmm8
	mulsd	.Lfour(%rip), %xmm8
	movapd	%xmm0, %xmm10
	subsd	%xmm8, %xmm10
	movapd	%xmm2, %xmm8
	mulsd	.Lthree(%rip), %xmm8
	addsd	%xmm8, %xmm10
	mulsd	%xmm9, %xmm9
	mulsd	448(%rsp), %xmm9
	mulsd	%xmm10, %xmm10
	mulsd	.Lquarter(%rip), %xmm10
	addsd	%xmm10, %xmm9
	movapd	%xmm9, %xmm5
	# b2
	movapd	%xmm2, %xmm8
	addsd	%xmm8, %xmm8
	movapd	%xmm1, %xmm9
	subsd	%xmm8, %xmm9
	addsd	%xmm3, %xmm9
	movapd	%xmm1, %xmm10
	subsd	%xmm3, %xmm10
	mulsd	%xmm9, %xmm9
	mulsd	448(%rsp), %xmm9
	mulsd	%xmm10, %xmm10
	mulsd	.Lquarter(%rip), %xmm10
	addsd	%xmm10, %xmm9
	movapd	%xmm9, %xmm6
	# b3
	movapd	%xmm3, %xmm8
	addsd	%xmm8, %xmm8
	movapd	%xmm2, %xmm9
	subsd	%xmm8, %xmm9
	addsd	%xmm4, %xmm9
	movapd	%xmm2, %xmm10
	mulsd	.Lthree(%rip), %xmm10
	movapd	%xmm3, %xmm8
	mulsd	.Lfour(%rip), %xmm8
	subsd	%xmm8, %xmm10
	addsd	%xmm4, %xmm10
	mulsd	%xmm9, %xmm9
	mulsd	448(%rsp), %xmm9
	mulsd	%xmm10, %xmm10
	mulsd	.Lquarter(%rip), %xmm10
	addsd	%xmm10, %xmm9
	movapd	%xmm9, %xmm7
	# tau
	movapd	%xmm5, %xmm11
	subsd	%xmm7, %xmm11
	andpd	.Labsmask(%rip), %xmm11
	movapd	%xmm5, %xmm8
	addsd	.Leps36(%rip), %xmm8
	movapd	%xmm11, %xmm12
	divsd	%xmm8, %xmm12
	addsd	.Lone(%rip), %xmm12
	movapd	%xmm12, %xmm5
	movapd	%xmm6, %xmm8
	addsd	.Leps36(%rip), %xmm8
	movapd	%xmm11, %xmm12
	divsd	%xmm8, %xmm12
	addsd	.Lone(%rip), %xmm12
	movapd	%xmm12, %xmm6
	movapd	%xmm7, %xmm8
	addsd	.Leps36(%rip), %xmm8
	movapd	%xmm11, %xmm12
	divsd	%xmm8, %xmm12
	addsd	.Lone(%rip), %xmm12
	movapd	%xmm12, %xmm7
	# up
	movsd	.Lp1(%rip), %xmm8
	mulsd	%xmm5, %xmm8
	movsd	.Lp6(%rip), %xmm9
	mulsd	%xmm6, %xmm9
	movsd	.Lp3(%rip), %xmm10
	mulsd	%xmm7, %xmm10
	movapd	%xmm8, %xmm11
	addsd	%xmm9, %xmm11
	addsd	%xmm10, %xmm11
	movsd	.Lone(%rip), %xmm12
	divsd	%xmm11, %xmm12
	mulsd	%xmm12, %xmm8
	mulsd	%xmm12, %xmm9
	mulsd	%xmm12, %xmm10
	movsd	456(%rsp), %xmm11
	mulsd	%xmm0, %xmm11
	movsd	464(%rsp), %xmm13
	mulsd	%xmm1, %xmm13
	addsd	%xmm13, %xmm11
	movsd	472(%rsp), %xmm13
	mulsd	%xmm2, %xmm13
	addsd	%xmm13, %xmm11
	mulsd	%xmm11, %xmm8
	movsd	480(%rsp), %xmm11
	mulsd	%xmm1, %xmm11
	movsd	488(%rsp), %xmm13
	mulsd	%xmm2, %xmm13
	addsd	%xmm13, %xmm11
	movsd	456(%rsp), %xmm13
	mulsd	%xmm3, %xmm13
	addsd	%xmm13, %xmm11
	mulsd	%xmm11, %xmm9
	movsd	456(%rsp), %xmm11
	mulsd	%xmm2, %xmm11
	movsd	488(%rsp), %xmm13
	mulsd	%xmm3, %xmm13
	addsd	%xmm13, %xmm11
	movsd	480(%rsp), %xmm13
	mulsd	%xmm4, %xmm13
	addsd	%xmm13, %xmm11
	mulsd	%xmm11, %xmm10
	addsd	%xmm9, %xmm8
	addsd	%xmm10, %xmm8
	mulsd	224(%rsp), %xmm8
	movsd	.Lone(%rip), %xmm11
	subsd	224(%rsp), %xmm11
	mulsd	%xmm2, %xmm11
	addsd	%xmm11, %xmm8
	movapd	%xmm8, %xmm14
	# um
	movsd	.Lp3(%rip), %xmm8
	mulsd	%xmm5, %xmm8
	movsd	.Lp6(%rip), %xmm9
	mulsd	%xmm6, %xmm9
	movsd	.Lp1(%rip), %xmm10
	mulsd	%xmm7, %xmm10
	movapd	%xmm8, %xmm11
	addsd	%xmm9, %xmm11
	addsd	%xmm10, %xmm11
	movsd	.Lone(%rip), %xmm12
	divsd	%xmm11, %xmm12
	mulsd	%xmm12, %xmm8
	mulsd	%xmm12, %xmm9
	mulsd	%xmm12, %xmm10
	movsd	480(%rsp), %xmm11
	mulsd	%xmm0, %xmm11
	movsd	488(%rsp), %xmm13
	mulsd	%xmm1, %xmm13
	addsd	%xmm13, %xmm11
	movsd	456(%rsp), %xmm13
	mulsd	%xmm2, %xmm13
	addsd	%xmm13, %xmm11
	mulsd	%xmm11, %xmm8
	movsd	456(%rsp), %xmm11
	mulsd	%xmm1, %xmm11
	movsd	488(%rsp), %xmm13
	mulsd	%xmm2, %xmm13
	addsd	%xmm13, %xmm11
	movsd	480(%rsp), %xmm13
	mulsd	%xmm3, %xmm13
	addsd	%xmm13, %xmm11
	mulsd	%xmm11, %xmm9
	movsd	472(%rsp), %xmm11
	mulsd	%xmm2, %xmm11
	movsd	464(%rsp), %xmm13
	mulsd	%xmm3, %xmm13
	addsd	%xmm13, %xmm11
	movsd	456(%rsp), %xmm13
	mulsd	%xmm4, %xmm13
	addsd	%xmm13, %xmm11
	mulsd	%xmm11, %xmm10
	addsd	%xmm9, %xmm8
	addsd	%xmm10, %xmm8
	mulsd	224(%rsp), %xmm8
	movsd	.Lone(%rip), %xmm11
	subsd	224(%rsp), %xmm11
	mulsd	%xmm2, %xmm11
	addsd	%xmm11, %xmm8
	movapd	%xmm8, %xmm15
	# limiter
	movapd	%xmm14, %xmm8
	subsd	%xmm2, %xmm8
	movapd	%xmm2, %xmm9
	subsd	%xmm15, %xmm9
	mulsd	%xmm9, %xmm8
	xorpd	%xmm10, %xmm10
	ucomisd	%xmm8, %xmm10
	jb	.Lrcst
	movapd	%xmm2, %xmm14
	movapd	%xmm2, %xmm15
.Lrcst:
	movsd	%xmm14, 128(%rsp,%rax)
	movsd	%xmm15, 64(%rsp,%rax)
	addq	$8, %rax
	cmpq	$56, %rax
	jne	.Lrc

	movsd	200(%rsp), %xmm0
	maxsd	128(%rsp), %xmm0
	movsd	%xmm0, 128(%rsp)
	movsd	208(%rsp), %xmm0
	maxsd	160(%rsp), %xmm0
	movsd	%xmm0, 160(%rsp)
	movsd	200(%rsp), %xmm0
	maxsd	64(%rsp), %xmm0
	movsd	%xmm0, 64(%rsp)
	movsd	208(%rsp), %xmm0
	maxsd	96(%rsp), %xmm0
	movsd	%xmm0, 96(%rsp)

	testq	%rbp, %rbp
	js	.Lcopy

	leaq	(%rbp,%rbp,4), %rax
	leaq	(%r15,%rax,8), %rdi
	xorl	%ecx, %ecx
	testq	%r14, %r14
	jz	.Lhd
	cmpq	$0, (%r13,%rbp,8)
	jne	.Lhs
	cmpq	$0, 8(%r13,%rbp,8)
	je	.Lhd
.Lhs:
	movl	$1, %ecx
.Lhd:
	movsd	0(%rsp), %xmm0
	movsd	8(%rsp), %xmm1
	movsd	32(%rsp), %xmm2
	movsd	64(%rsp), %xmm3
	movsd	72(%rsp), %xmm4
	movsd	96(%rsp), %xmm5
	movsd	192(%rsp), %xmm6
	xorpd	%xmm7, %xmm7
	ucomisd	%xmm0, %xmm6
	jbe	1f
	ucomisd	%xmm7, %xmm0
	ja	.Lzero
1:	ucomisd	%xmm3, %xmm6
	jbe	1f
	ucomisd	%xmm7, %xmm3
	ja	.Lzero
1:	ucomisd	%xmm2, %xmm6
	jbe	1f
	ucomisd	%xmm7, %xmm2
	ja	.Lzero
1:	ucomisd	%xmm5, %xmm6
	jbe	1f
	ucomisd	%xmm7, %xmm5
	ja	.Lzero
1:
	movsd	40(%rsp), %xmm8
	mulsd	%xmm2, %xmm8
	divsd	%xmm0, %xmm8
	sqrtsd	%xmm8, %xmm8
	movsd	104(%rsp), %xmm9
	mulsd	%xmm5, %xmm9
	divsd	%xmm3, %xmm9
	sqrtsd	%xmm9, %xmm9
	movapd	%xmm1, %xmm10
	subsd	%xmm8, %xmm10
	movapd	%xmm4, %xmm11
	subsd	%xmm9, %xmm11
	minsd	%xmm11, %xmm10
	movapd	%xmm1, %xmm11
	addsd	%xmm8, %xmm11
	movapd	%xmm4, %xmm12
	addsd	%xmm9, %xmm12
	maxsd	%xmm12, %xmm11
	# left states
	movsd	8(%rsp), %xmm8
	mulsd	%xmm8, %xmm8
	movsd	16(%rsp), %xmm9
	mulsd	%xmm9, %xmm9
	addsd	%xmm9, %xmm8
	movsd	24(%rsp), %xmm9
	mulsd	%xmm9, %xmm9
	addsd	%xmm9, %xmm8
	movsd	%xmm0, 240(%rsp)
	movapd	%xmm0, %xmm9
	mulsd	8(%rsp), %xmm9
	movsd	%xmm9, 248(%rsp)
	movapd	%xmm0, %xmm9
	mulsd	16(%rsp), %xmm9
	movsd	%xmm9, 256(%rsp)
	movapd	%xmm0, %xmm9
	mulsd	24(%rsp), %xmm9
	movsd	%xmm9, 264(%rsp)
	movsd	.Lhalf(%rip), %xmm9
	mulsd	%xmm0, %xmm9
	mulsd	%xmm8, %xmm9
	addsd	48(%rsp), %xmm9
	movsd	%xmm9, 272(%rsp)
	movapd	%xmm0, %xmm12
	mulsd	%xmm1, %xmm12
	movsd	%xmm12, 320(%rsp)
	movapd	%xmm12, %xmm13
	mulsd	%xmm1, %xmm13
	addsd	%xmm2, %xmm13
	movsd	%xmm13, 328(%rsp)
	movapd	%xmm12, %xmm13
	mulsd	16(%rsp), %xmm13
	movsd	%xmm13, 336(%rsp)
	movapd	%xmm12, %xmm13
	mulsd	24(%rsp), %xmm13
	movsd	%xmm13, 344(%rsp)
	movapd	%xmm9, %xmm13
	addsd	%xmm2, %xmm13
	mulsd	%xmm1, %xmm13
	movsd	%xmm13, 352(%rsp)
	# right states
	movsd	72(%rsp), %xmm8
	mulsd	%xmm8, %xmm8
	movsd	80(%rsp), %xmm9
	mulsd	%xmm9, %xmm9
	addsd	%xmm9, %xmm8
	movsd	88(%rsp), %xmm9
	mulsd	%xmm9, %xmm9
	addsd	%xmm9, %xmm8
	movsd	%xmm3, 280(%rsp)
	movapd	%xmm3, %xmm9
	mulsd	72(%rsp), %xmm9
	movsd	%xmm9, 288(%rsp)
	movapd	%xmm3, %xmm9
	mulsd	80(%rsp), %xmm9
	movsd	%xmm9, 296(%rsp)
	movapd	%xmm3, %xmm9
	mulsd	88(%rsp), %xmm9
	movsd	%xmm9, 304(%rsp)
	movsd	.Lhalf(%rip), %xmm9
	mulsd	%xmm3, %xmm9
	mulsd	%xmm8, %xmm9
	addsd	112(%rsp), %xmm9
	movsd	%xmm9, 312(%rsp)
	movapd	%xmm3, %xmm12
	mulsd	%xmm4, %xmm12
	movsd	%xmm12, 360(%rsp)
	movapd	%xmm12, %xmm13
	mulsd	%xmm4, %xmm13
	addsd	%xmm5, %xmm13
	movsd	%xmm13, 368(%rsp)
	movapd	%xmm12, %xmm13
	mulsd	80(%rsp), %xmm13
	movsd	%xmm13, 376(%rsp)
	movapd	%xmm12, %xmm13
	mulsd	88(%rsp), %xmm13
	movsd	%xmm13, 384(%rsp)
	movapd	%xmm9, %xmm13
	addsd	%xmm5, %xmm13
	mulsd	%xmm4, %xmm13
	movsd	%xmm13, 392(%rsp)

	testl	%ecx, %ecx
	jz	.Lhllc
	ucomisd	%xmm7, %xmm10
	ja	.LcopyFL
	ucomisd	%xmm11, %xmm7
	ja	.LcopyFR
	movapd	%xmm11, %xmm12
	mulsd	%xmm10, %xmm12
	movapd	%xmm11, %xmm13
	subsd	%xmm10, %xmm13
	xorl	%eax, %eax
2:
	movapd	%xmm11, %xmm8
	mulsd	320(%rsp,%rax), %xmm8
	movapd	%xmm10, %xmm9
	mulsd	360(%rsp,%rax), %xmm9
	subsd	%xmm9, %xmm8
	movsd	280(%rsp,%rax), %xmm9
	subsd	240(%rsp,%rax), %xmm9
	mulsd	%xmm12, %xmm9
	addsd	%xmm9, %xmm8
	divsd	%xmm13, %xmm8
	movsd	%xmm8, (%rdi,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	2b
	jmp	.Lavisc

.Lhllc:
	ucomisd	%xmm7, %xmm10
	jae	.LcopyFL
	movapd	%xmm10, %xmm12
	subsd	%xmm1, %xmm12
	movapd	%xmm11, %xmm13
	subsd	%xmm4, %xmm13
	movapd	%xmm3, %xmm8
	mulsd	%xmm4, %xmm8
	mulsd	%xmm13, %xmm8
	movapd	%xmm0, %xmm9
	mulsd	%xmm1, %xmm9
	mulsd	%xmm12, %xmm9
	subsd	%xmm9, %xmm8
	addsd	%xmm2, %xmm8
	subsd	%xmm5, %xmm8
	movapd	%xmm3, %xmm9
	mulsd	%xmm13, %xmm9
	movapd	%xmm0, %xmm14
	mulsd	%xmm12, %xmm14
	subsd	%xmm14, %xmm9
	divsd	%xmm9, %xmm8
	movapd	%xmm8, %xmm15
	subsd	%xmm1, %xmm15
	mulsd	%xmm15, %xmm14
	addsd	%xmm2, %xmm14
	ucomisd	%xmm7, %xmm8
	jae	.Lleft
	ucomisd	%xmm7, %xmm11
	jae	.Lright
	jmp	.LcopyFR
.Lleft:
	movapd	%xmm10, %xmm6
	movapd	%xmm12, %xmm9
	movapd	%xmm10, %xmm15
	subsd	%xmm8, %xmm15
	movapd	%xmm2, %xmm7
	movapd	%xmm1, %xmm13
	leaq	240(%rsp), %r10
	leaq	320(%rsp), %r11
	jmp	.Lstar
.Lright:
	movapd	%xmm11, %xmm6
	movapd	%xmm13, %xmm9
	movapd	%xmm11, %xmm15
	subsd	%xmm8, %xmm15
	movapd	%xmm5, %xmm7
	movapd	%xmm4, %xmm13
	leaq	280(%rsp), %r10
	leaq	360(%rsp), %r11
.Lstar:
	movsd	(%r10), %xmm0
	mulsd	%xmm9, %xmm0
	divsd	%xmm15, %xmm0
	movsd	%xmm0, 400(%rsp)
	movapd	%xmm0, %xmm1
	mulsd	%xmm8, %xmm1
	movsd	%xmm1, 408(%rsp)
	movsd	16(%r10), %xmm0
	mulsd	%xmm9, %xmm0
	divsd	%xmm15, %xmm0
	movsd	%xmm0, 416(%rsp)
	movsd	24(%r10), %xmm0
	mulsd	%xmm9, %xmm0
	divsd	%xmm15, %xmm0
	movsd	%xmm0, 424(%rsp)
	movsd	32(%r10), %xmm0
	mulsd	%xmm9, %xmm0
	divsd	%xmm15, %xmm0
	movapd	%xmm14, %xmm1
	mulsd	%xmm8, %xmm1
	movapd	%xmm7, %xmm2
	mulsd	%xmm13, %xmm2
	subsd	%xmm2, %xmm1
	divsd	%xmm15, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, 432(%rsp)
	xorl	%eax, %eax
3:
	movsd	400(%rsp,%rax), %xmm0
	subsd	(%r10,%rax), %xmm0
	mulsd	%xmm6, %xmm0
	addsd	(%r11,%rax), %xmm0
	movsd	%xmm0, (%rdi,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	3b
	jmp	.Lavisc

.LcopyFL:
	movupd	320(%rsp), %xmm0
	movupd	336(%rsp), %xmm1
	movsd	352(%rsp), %xmm2
	movupd	%xmm0, (%rdi)
	movupd	%xmm1, 16(%rdi)
	movsd	%xmm2, 32(%rdi)
	jmp	.Lavisc
.LcopyFR:
	movupd	360(%rsp), %xmm0
	movupd	376(%rsp), %xmm1
	movsd	392(%rsp), %xmm2
	movupd	%xmm0, (%rdi)
	movupd	%xmm1, 16(%rdi)
	movsd	%xmm2, 32(%rdi)
	jmp	.Lavisc
.Lzero:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, (%rdi)
	movsd	%xmm0, 8(%rdi)
	movsd	%xmm0, 16(%rdi)
	movsd	%xmm0, 24(%rdi)
	movsd	%xmm0, 32(%rdi)

.Lavisc:
	leaq	-56(%rsi), %r10
	movsd	8(%rsi), %xmm0
	subsd	8(%r10), %xmm0
	xorpd	.Lsignmask(%rip), %xmm0
	xorpd	%xmm7, %xmm7
	maxsd	%xmm7, %xmm0
	mulsd	216(%rsp), %xmm0
	# ea
	movsd	8(%r10), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	16(%r10), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	24(%r10), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	(%r10), %xmm2
	mulsd	.Lhalf(%rip), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	48(%r10), %xmm2
	# eb
	movsd	8(%rsi), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	16(%rsi), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm1
	movsd	24(%rsi), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm1
	movsd	(%rsi), %xmm3
	mulsd	.Lhalf(%rip), %xmm3
	mulsd	%xmm1, %xmm3
	addsd	48(%rsi), %xmm3
	# F0
	movsd	(%r10), %xmm4
	subsd	(%rsi), %xmm4
	mulsd	%xmm0, %xmm4
	addsd	(%rdi), %xmm4
	movsd	%xmm4, (%rdi)
	# F1
	movsd	(%r10), %xmm4
	mulsd	8(%r10), %xmm4
	movsd	(%rsi), %xmm5
	mulsd	8(%rsi), %xmm5
	subsd	%xmm5, %xmm4
	mulsd	%xmm0, %xmm4
	addsd	8(%rdi), %xmm4
	movsd	%xmm4, 8(%rdi)
	# F2
	movsd	(%r10), %xmm4
	mulsd	16(%r10), %xmm4
	movsd	(%rsi), %xmm5
	mulsd	16(%rsi), %xmm5
	subsd	%xmm5, %xmm4
	mulsd	%xmm0, %xmm4
	addsd	16(%rdi), %xmm4
	movsd	%xmm4, 16(%rdi)
	# F3
	movsd	(%r10), %xmm4
	mulsd	24(%r10), %xmm4
	movsd	(%rsi), %xmm5
	mulsd	24(%rsi), %xmm5
	subsd	%xmm5, %xmm4
	mulsd	%xmm0, %xmm4
	addsd	24(%rdi), %xmm4
	movsd	%xmm4, 24(%rdi)
	# F4
	movapd	%xmm2, %xmm4
	subsd	%xmm3, %xmm4
	mulsd	%xmm0, %xmm4
	addsd	32(%rdi), %xmm4
	movsd	%xmm4, 32(%rdi)

.Lcopy:
	movupd	128(%rsp), %xmm0
	movupd	144(%rsp), %xmm1
	movupd	160(%rsp), %xmm2
	movsd	176(%rsp), %xmm3
	movupd	%xmm0, (%rsp)
	movupd	%xmm1, 16(%rsp)
	movupd	%xmm2, 32(%rsp)
	movsd	%xmm3, 48(%rsp)
	incq	%rbp
	jmp	.Lcloop

.Ldone:
	addq	$504, %rsp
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
.Labsmask:
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
.Lsignmask:
	.quad	0x8000000000000000, 0x8000000000000000
.Lone:		.double	1.0
.Lhalf:		.double	0.5
.Lquarter:	.double	0.25
.Lthree:	.double	3.0
.Lfour:		.double	4.0
.Lp1:		.double	0.1
.Lp3:		.double	0.3
.Lp6:		.double	0.6
.L085:		.double	0.85
.L075:		.double	0.75
.Leps36:	.double	1e-36
.Leps99:	.double	1e-99
.Lc13:		.double	13.0
.Lc12:		.double	12.0
.Lc2:		.double	2.0
.Lc6:		.double	6.0
.Lcm7:		.double	-7.0
.Lc11:		.double	11.0
.Lcm1:		.double	-1.0
.Lc5:		.double	5.0
	.section .note.GNU-stack,"",@progbits
