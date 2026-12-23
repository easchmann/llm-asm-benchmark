	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	pushq	%rbp
	movq	%rsp, %rbp

	xorl	%r8d, %r8d			# i = 0
.Louter:
	cmpq	%rdi, %r8
	jge	.Ldone

	leaq	1(%r8), %r9			# limit = i + 1

	# row pointer: L + i * n
	movq	%r8, %rax
	imulq	%rdi, %rax
	leaq	(%rsi,%rax,8), %r10

	# zero accumulators
	vxorpd	%ymm0, %ymm0, %ymm0		# vector accumulator (4 lanes)
	vxorpd	%xmm3, %xmm3, %xmm3		# scalar accumulator (tail)

	xorl	%r11d, %r11d			# j = 0

	# vectorised loop for chunks of 4 elements
.Lvec:
	movq	%r9, %rax
	subq	%r11, %rax
	cmpq	$4, %rax
	jl	.Lscalar_tail

	vmovupd	(%r10,%r11,8), %ymm1
	vmovupd	(%rdx,%r11,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r11
	jmp	.Lvec

	# scalar tail for remaining 0..3 elements
.Lscalar_tail:
	cmpq	%r9, %r11
	jge	.Lsum

	movsd	(%r10,%r11,8), %xmm1
	movsd	(%rdx,%r11,8), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm3
	incq	%r11
	jmp	.Lscalar_tail

	# reduce the 4 lanes of the vector accumulator
.Lsum:
	vextractf128	$1, %ymm0, %xmm1	# high lane -> xmm1
	vaddpd		%xmm1, %xmm0, %xmm0	# xmm0 = (s0+s2, s1+s3)
	vhaddpd		%xmm0, %xmm0, %xmm0	# xmm0 = (sum, sum)
	vaddsd		%xmm0, %xmm3, %xmm3	# add vector sum to scalar tail

	# store result to y[i]
	vmovsd	%xmm3, (%rcx,%r8,8)

	incq	%r8
	jmp	.Louter

.Ldone:
	vzeroupper
	popq	%rbp
	ret
.size	trmv, .-trmv
