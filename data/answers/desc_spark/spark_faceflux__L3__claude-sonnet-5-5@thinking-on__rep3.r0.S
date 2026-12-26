	.text
	.globl spark_faceflux
	.type spark_faceflux, @function

# Flattening contribution of cell j = c+m; running minimum in xmm7.
# Needs: rdi = cell c, xmm13 = 1.0, xmm14 = 0.85-0.75, xmm15 = 0.
.macro FLAT m
	movsd	(32+56*(\m+1))(%rdi), %xmm0
	subsd	(32+56*(\m-1))(%rdi), %xmm0
	andpd	absmask(%rip), %xmm0
	movsd	(32+56*(\m+2))(%rdi), %xmm1
	subsd	(32+56*(\m-2))(%rdi), %xmm1
	andpd	absmask(%rip), %xmm1
	maxsd	c1e99(%rip), %xmm1
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	movsd	(40+56*\m)(%rdi), %xmm3
	mulsd	(32+56*\m)(%rdi), %xmm3
	divsd	%xmm3, %xmm0
	movsd	(8+56*(\m+1))(%rdi), %xmm4
	comisd	(8+56*(\m-1))(%rdi), %xmm4
	jae	1f
	movsd	c085(%rip), %xmm5
	subsd	%xmm2, %xmm5
	divsd	%xmm14, %xmm5
	maxsd	%xmm15, %xmm5
	minsd	%xmm13, %xmm5
	movsd	c075(%rip), %xmm6
	subsd	%xmm0, %xmm6
	divsd	c05(%rip), %xmm6
	minsd	%xmm13, %xmm6
	maxsd	%xmm6, %xmm5
	minsd	%xmm5, %xmm7
1:
.endm

.macro CK r
	addsd	eps36(%rip), \r
	movapd	%xmm8, %xmm9
	divsd	\r, %xmm9
	addsd	%xmm13, %xmm9
	movapd	%xmm9, \r
.endm

.macro TCHK a
	movsd	\a, %xmm0
	comisd	%xmm15, %xmm0
	jbe	2f
	comisd	%xmm14, %xmm0
	jb	.Lzero
2:
.endm

# rdi = pointer to cell c (var 0), rsi = output buffer (right[7], left[7])
.Lrecon:
	movsd	c085(%rip), %xmm14
	subsd	c075(%rip), %xmm14
	xorpd	%xmm15, %xmm15
	movsd	one(%rip), %xmm13
	movapd	%xmm13, %xmm7
	FLAT -1
	FLAT 0
	FLAT 1
	movapd	%xmm7, %xmm12
	xorl	%eax, %eax
.Lw:
	movsd	-112(%rdi,%rax), %xmm0
	movsd	-56(%rdi,%rax), %xmm1
	movsd	(%rdi,%rax), %xmm2
	movsd	56(%rdi,%rax), %xmm3
	movsd	112(%rdi,%rax), %xmm4
	# b1
	movapd	%xmm1, %xmm8
	addsd	%xmm8, %xmm8
	movapd	%xmm0, %xmm5
	subsd	%xmm8, %xmm5
	addsd	%xmm2, %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	k1312(%rip), %xmm5
	addsd	%xmm8, %xmm8
	movapd	%xmm0, %xmm9
	subsd	%xmm8, %xmm9
	movapd	%xmm2, %xmm10
	mulsd	c3(%rip), %xmm10
	addsd	%xmm10, %xmm9
	mulsd	%xmm9, %xmm9
	mulsd	k025(%rip), %xmm9
	addsd	%xmm9, %xmm5
	# b2
	movapd	%xmm2, %xmm8
	addsd	%xmm8, %xmm8
	movapd	%xmm1, %xmm6
	subsd	%xmm8, %xmm6
	addsd	%xmm3, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	k1312(%rip), %xmm6
	movapd	%xmm1, %xmm9
	subsd	%xmm3, %xmm9
	mulsd	%xmm9, %xmm9
	mulsd	k025(%rip), %xmm9
	addsd	%xmm9, %xmm6
	# b3
	movapd	%xmm3, %xmm8
	addsd	%xmm8, %xmm8
	movapd	%xmm2, %xmm7
	subsd	%xmm8, %xmm7
	addsd	%xmm4, %xmm7
	mulsd	%xmm7, %xmm7
	mulsd	k1312(%rip), %xmm7
	movapd	%xmm2, %xmm9
	mulsd	c3(%rip), %xmm9
	movapd	%xmm3, %xmm10
	mulsd	c4(%rip), %xmm10
	subsd	%xmm10, %xmm9
	addsd	%xmm4, %xmm9
	mulsd	%xmm9, %xmm9
	mulsd	k025(%rip), %xmm9
	addsd	%xmm9, %xmm7
	# tau
	movapd	%xmm5, %xmm8
	subsd	%xmm7, %xmm8
	andpd	absmask(%rip), %xmm8
	CK %xmm5
	CK %xmm6
	CK %xmm7
	# right face weights
	movapd	%xmm5, %xmm8
	mulsd	c01(%rip), %xmm8
	movapd	%xmm6, %xmm9
	mulsd	c06(%rip), %xmm9
	movapd	%xmm7, %xmm10
	mulsd	c03(%rip), %xmm10
	movapd	%xmm8, %xmm11
	addsd	%xmm9, %xmm11
	addsd	%xmm10, %xmm11
	divsd	%xmm11, %xmm8
	divsd	%xmm11, %xmm9
	divsd	%xmm11, %xmm10
	movapd	%xmm0, %xmm14
	addsd	%xmm14, %xmm14
	movapd	%xmm1, %xmm15
	mulsd	c7(%rip), %xmm15
	subsd	%xmm15, %xmm14
	movapd	%xmm2, %xmm15
	mulsd	c11(%rip), %xmm15
	addsd	%xmm15, %xmm14
	divsd	c6(%rip), %xmm14
	mulsd	%xmm14, %xmm8
	movapd	%xmm2, %xmm14
	mulsd	c5(%rip), %xmm14
	subsd	%xmm1, %xmm14
	movapd	%xmm3, %xmm15
	addsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	divsd	c6(%rip), %xmm14
	mulsd	%xmm14, %xmm9
	addsd	%xmm9, %xmm8
	movapd	%xmm2, %xmm14
	addsd	%xmm14, %xmm14
	movapd	%xmm3, %xmm15
	mulsd	c5(%rip), %xmm15
	addsd	%xmm15, %xmm14
	subsd	%xmm4, %xmm14
	divsd	c6(%rip), %xmm14
	mulsd	%xmm14, %xmm10
	addsd	%xmm10, %xmm8
	# mix
	mulsd	%xmm12, %xmm8
	movapd	%xmm13, %xmm14
	subsd	%xmm12, %xmm14
	mulsd	%xmm2, %xmm14
	addsd	%xmm14, %xmm8
	movsd	%xmm8, (%rsi,%rax)
	# left face weights
	movapd	%xmm5, %xmm8
	mulsd	c03(%rip), %xmm8
	movapd	%xmm6, %xmm9
	mulsd	c06(%rip), %xmm9
	movapd	%xmm7, %xmm10
	mulsd	c01(%rip), %xmm10
	movapd	%xmm8, %xmm11
	addsd	%xmm9, %xmm11
	addsd	%xmm10, %xmm11
	divsd	%xmm11, %xmm8
	divsd	%xmm11, %xmm9
	divsd	%xmm11, %xmm10
	movapd	%xmm1, %xmm14
	mulsd	c5(%rip), %xmm14
	subsd	%xmm0, %xmm14
	movapd	%xmm2, %xmm15
	addsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	divsd	c6(%rip), %xmm14
	mulsd	%xmm14, %xmm8
	movapd	%xmm1, %xmm14
	addsd	%xmm14, %xmm14
	movapd	%xmm2, %xmm15
	mulsd	c5(%rip), %xmm15
	addsd	%xmm15, %xmm14
	subsd	%xmm3, %xmm14
	divsd	c6(%rip), %xmm14
	mulsd	%xmm14, %xmm9
	addsd	%xmm9, %xmm8
	movapd	%xmm2, %xmm14
	mulsd	c11(%rip), %xmm14
	movapd	%xmm3, %xmm15
	mulsd	c7(%rip), %xmm15
	subsd	%xmm15, %xmm14
	movapd	%xmm4, %xmm15
	addsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	divsd	c6(%rip), %xmm14
	mulsd	%xmm14, %xmm10
	addsd	%xmm10, %xmm8
	# mix
	mulsd	%xmm12, %xmm8
	movapd	%xmm13, %xmm14
	subsd	%xmm12, %xmm14
	mulsd	%xmm2, %xmm14
	addsd	%xmm14, %xmm8
	# monotonicity
	movsd	(%rsi,%rax), %xmm9
	movapd	%xmm9, %xmm10
	subsd	%xmm2, %xmm10
	movapd	%xmm2, %xmm11
	subsd	%xmm8, %xmm11
	mulsd	%xmm11, %xmm10
	xorpd	%xmm11, %xmm11
	comisd	%xmm11, %xmm10
	ja	3f
	movapd	%xmm2, %xmm9
	movapd	%xmm2, %xmm8
3:
	movsd	%xmm9, (%rsi,%rax)
	movsd	%xmm8, 56(%rsi,%rax)
	addq	$8, %rax
	cmpq	$56, %rax
	jne	.Lw
	# floors
	movsd	8(%rbp), %xmm0
	maxsd	(%rsi), %xmm0
	movsd	%xmm0, (%rsi)
	movsd	8(%rbp), %xmm0
	maxsd	56(%rsi), %xmm0
	movsd	%xmm0, 56(%rsi)
	movsd	16(%rbp), %xmm0
	maxsd	32(%rsi), %xmm0
	movsd	%xmm0, 32(%rsi)
	movsd	16(%rbp), %xmm0
	maxsd	88(%rsi), %xmm0
	movsd	%xmm0, 88(%rsi)
	ret

# rdi = state (7 doubles), rsi = out: U[5] at 0, F[5] at 40
# returns xmm0 = u-c, xmm1 = u+c
.Lside:
	movsd	(%rdi), %xmm2
	movsd	8(%rdi), %xmm3
	movsd	16(%rdi), %xmm4
	movsd	24(%rdi), %xmm5
	movsd	32(%rdi), %xmm6
	movsd	40(%rdi), %xmm7
	mulsd	%xmm6, %xmm7
	divsd	%xmm2, %xmm7
	sqrtsd	%xmm7, %xmm7
	movapd	%xmm3, %xmm0
	subsd	%xmm7, %xmm0
	movapd	%xmm3, %xmm1
	addsd	%xmm7, %xmm1
	movapd	%xmm3, %xmm8
	mulsd	%xmm8, %xmm8
	movapd	%xmm4, %xmm9
	mulsd	%xmm9, %xmm9
	addsd	%xmm9, %xmm8
	movapd	%xmm5, %xmm9
	mulsd	%xmm9, %xmm9
	addsd	%xmm9, %xmm8
	movsd	half(%rip), %xmm9
	mulsd	%xmm2, %xmm9
	mulsd	%xmm9, %xmm8
	addsd	48(%rdi), %xmm8
	movsd	%xmm2, (%rsi)
	movapd	%xmm2, %xmm9
	mulsd	%xmm3, %xmm9
	movsd	%xmm9, 8(%rsi)
	movsd	%xmm9, 40(%rsi)
	movapd	%xmm2, %xmm10
	mulsd	%xmm4, %xmm10
	movsd	%xmm10, 16(%rsi)
	movapd	%xmm2, %xmm10
	mulsd	%xmm5, %xmm10
	movsd	%xmm10, 24(%rsi)
	movsd	%xmm8, 32(%rsi)
	movapd	%xmm9, %xmm10
	mulsd	%xmm3, %xmm10
	addsd	%xmm6, %xmm10
	movsd	%xmm10, 48(%rsi)
	movapd	%xmm9, %xmm10
	mulsd	%xmm4, %xmm10
	movsd	%xmm10, 56(%rsi)
	movapd	%xmm9, %xmm10
	mulsd	%xmm5, %xmm10
	movsd	%xmm10, 64(%rsi)
	movapd	%xmm8, %xmm10
	addsd	%xmm6, %xmm10
	mulsd	%xmm3, %xmm10
	movsd	%xmm10, 72(%rsi)
	ret

spark_faceflux:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$472, %rsp
	movq	%rsp, %rbp
	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%r8, %r15
	movsd	%xmm0, 0(%rbp)
	movsd	%xmm1, 8(%rbp)
	movsd	%xmm2, 16(%rbp)
	movsd	%xmm3, 24(%rbp)
	movq	%rcx, 32(%rbp)
	leaq	40(%rbp), %r8
	leaq	152(%rbp), %r9
	leaq	168(%r13), %rdi
	movq	%r8, %rsi
	call	.Lrecon
	xorl	%ebx, %ebx
.Lloop:
	imulq	$56, %rbx, %rdi
	leaq	224(%r13,%rdi), %rdi
	movq	%r9, %rsi
	call	.Lrecon
	xorpd	%xmm15, %xmm15
	movsd	0(%rbp), %xmm14
	TCHK	(%r8)
	TCHK	32(%r8)
	TCHK	56(%r9)
	TCHK	88(%r9)
	movq	%r8, %rdi
	leaq	264(%rbp), %rsi
	call	.Lside
	movsd	%xmm0, 424(%rbp)
	movsd	%xmm1, 432(%rbp)
	leaq	56(%r9), %rdi
	leaq	344(%rbp), %rsi
	call	.Lside
	movapd	%xmm0, %xmm14
	minsd	424(%rbp), %xmm14
	movapd	%xmm1, %xmm15
	maxsd	432(%rbp), %xmm15
	xorpd	%xmm12, %xmm12
	cmpq	$0, 32(%rbp)
	je	.Lhllc
	cmpq	$0, (%r14,%rbx,8)
	jne	.Lhll
	cmpq	$0, 8(%r14,%rbx,8)
	je	.Lhllc
.Lhll:
	comisd	%xmm12, %xmm14
	ja	.LcopyL
	comisd	%xmm12, %xmm15
	jb	.LcopyR
	movapd	%xmm15, %xmm13
	mulsd	%xmm14, %xmm13
	movapd	%xmm15, %xmm12
	subsd	%xmm14, %xmm12
	xorl	%eax, %eax
4:
	movsd	304(%rbp,%rax), %xmm0
	mulsd	%xmm15, %xmm0
	movsd	384(%rbp,%rax), %xmm1
	mulsd	%xmm14, %xmm1
	subsd	%xmm1, %xmm0
	movsd	344(%rbp,%rax), %xmm1
	subsd	264(%rbp,%rax), %xmm1
	mulsd	%xmm13, %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm12, %xmm0
	movsd	%xmm0, (%r15,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	4b
	jmp	.Lvisc
.LcopyL:
	leaq	304(%rbp), %rsi
	jmp	.Lcopy
.LcopyR:
	leaq	384(%rbp), %rsi
.Lcopy:
	xorl	%eax, %eax
5:
	movsd	(%rsi,%rax), %xmm0
	movsd	%xmm0, (%r15,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	5b
	jmp	.Lvisc
.Lhllc:
	comisd	%xmm12, %xmm14
	jae	.LcopyL
	movapd	%xmm14, %xmm4
	subsd	8(%r8), %xmm4
	mulsd	(%r8), %xmm4
	movapd	%xmm15, %xmm5
	subsd	64(%r9), %xmm5
	mulsd	56(%r9), %xmm5
	movapd	%xmm15, %xmm6
	subsd	64(%r9), %xmm6
	mulsd	384(%rbp), %xmm6
	movapd	%xmm14, %xmm7
	subsd	8(%r8), %xmm7
	mulsd	304(%rbp), %xmm7
	subsd	%xmm7, %xmm6
	addsd	32(%r8), %xmm6
	subsd	88(%r9), %xmm6
	movapd	%xmm5, %xmm7
	subsd	%xmm4, %xmm7
	divsd	%xmm7, %xmm6
	movapd	%xmm6, %xmm12
	subsd	8(%r8), %xmm12
	mulsd	%xmm4, %xmm12
	addsd	32(%r8), %xmm12
	movapd	%xmm6, %xmm11
	xorpd	%xmm0, %xmm0
	comisd	%xmm0, %xmm11
	jb	.Lnotleft
	movapd	%xmm14, %xmm10
	movq	%r8, %rdi
	leaq	264(%rbp), %rsi
	jmp	.Lstar
.Lnotleft:
	comisd	%xmm0, %xmm15
	jb	.LcopyR
	movapd	%xmm15, %xmm10
	leaq	56(%r9), %rdi
	leaq	344(%rbp), %rsi
.Lstar:
	movapd	%xmm10, %xmm0
	subsd	%xmm11, %xmm0
	movapd	%xmm10, %xmm1
	subsd	8(%rdi), %xmm1
	divsd	%xmm0, %xmm1
	movapd	%xmm12, %xmm2
	mulsd	%xmm11, %xmm2
	movsd	32(%rdi), %xmm3
	mulsd	8(%rdi), %xmm3
	subsd	%xmm3, %xmm2
	divsd	%xmm0, %xmm2
	movsd	32(%rsi), %xmm3
	mulsd	%xmm1, %xmm3
	addsd	%xmm3, %xmm2
	movsd	(%rsi), %xmm4
	mulsd	%xmm1, %xmm4
	movapd	%xmm4, %xmm5
	mulsd	%xmm11, %xmm5
	movsd	16(%rsi), %xmm6
	mulsd	%xmm1, %xmm6
	movsd	24(%rsi), %xmm7
	mulsd	%xmm1, %xmm7
	subsd	0(%rsi), %xmm4
	mulsd	%xmm10, %xmm4
	addsd	40(%rsi), %xmm4
	movsd	%xmm4, 0(%r15)
	subsd	8(%rsi), %xmm5
	mulsd	%xmm10, %xmm5
	addsd	48(%rsi), %xmm5
	movsd	%xmm5, 8(%r15)
	subsd	16(%rsi), %xmm6
	mulsd	%xmm10, %xmm6
	addsd	56(%rsi), %xmm6
	movsd	%xmm6, 16(%r15)
	subsd	24(%rsi), %xmm7
	mulsd	%xmm10, %xmm7
	addsd	64(%rsi), %xmm7
	movsd	%xmm7, 24(%r15)
	subsd	32(%rsi), %xmm2
	mulsd	%xmm10, %xmm2
	addsd	72(%rsi), %xmm2
	movsd	%xmm2, 32(%r15)
	jmp	.Lvisc
.Lzero:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 0(%r15)
	movsd	%xmm0, 8(%r15)
	movsd	%xmm0, 16(%r15)
	movsd	%xmm0, 24(%r15)
	movsd	%xmm0, 32(%r15)
.Lvisc:
	imulq	$56, %rbx, %rdx
	leaq	224(%r13,%rdx), %rdx
	leaq	-56(%rdx), %rdi
	leaq	264(%rbp), %rsi
	call	.Lside
	movq	%rdx, %rdi
	leaq	344(%rbp), %rsi
	call	.Lside
	movsd	-48(%rdx), %xmm0
	subsd	8(%rdx), %xmm0
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	24(%rbp), %xmm0
	xorl	%eax, %eax
6:
	movsd	264(%rbp,%rax), %xmm1
	subsd	344(%rbp,%rax), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	(%r15,%rax), %xmm1
	movsd	%xmm1, (%r15,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	6b
	addq	$40, %r15
	xchgq	%r8, %r9
	incq	%rbx
	cmpq	%r12, %rbx
	jle	.Lloop
	addq	$472, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size spark_faceflux, .-spark_faceflux

	.section .rodata
	.balign 16
absmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.balign 8
c1e99:	.double 1e-99
c085:	.double 0.85
c075:	.double 0.75
c05:	.double 0.5
k1312:	.double 1.0833333333333333
k025:	.double 0.25
eps36:	.double 1e-36
c01:	.double 0.1
c06:	.double 0.6
c03:	.double 0.3
c3:	.double 3.0
c4:	.double 4.0
c5:	.double 5.0
c6:	.double 6.0
c7:	.double 7.0
c11:	.double 11.0
one:	.double 1.0
half:	.double 0.5

	.section .note.GNU-stack,"",@progbits
