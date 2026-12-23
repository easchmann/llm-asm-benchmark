	.text
	.globl	trmv
	.type	trmv, @function
	.p2align	4
trmv:
	# rdi = n, rsi = L, rdx = x, rcx = y
	movq	%rdi, %r10
	salq	$3, %r10              # row stride in bytes
	movq	%rsi, %r8             # pointer to current row
	xorl	%r9d, %r9d            # row index i

.Lrow:
	leaq	1(%r9), %rax          # number of elements in this row
	movq	%r8, %r11             # current element of L
	movq	%rdx, %rsi            # current element of x
	vxorpd	%ymm0, %ymm0, %ymm0   # vector accumulator

	cmpq	$4, %rax
	jb	.Lreduce

	.p2align	4
.Lvector_loop:
	vmovupd	(%r11), %ymm1
	vmovupd	(%rsi), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$32, %r11
	addq	$32, %rsi
	subq	$4, %rax
	cmpq	$4, %rax
	jae	.Lvector_loop

.Lreduce:
	# Horizontal sum of the four double-precision lanes.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	testq	%rax, %rax
	jz	.Lstore

	.p2align	4
.Lscalar_tail:
	vmovsd	(%r11), %xmm1
	vmulsd	(%rsi), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$8, %r11
	addq	$8, %rsi
	decq	%rax
	jnz	.Lscalar_tail

.Lstore:
	vmovsd	%xmm0, (%rcx,%r9,8)
	addq	%r10, %r8             # advance to the next matrix row
	incq	%r9
	cmpq	%rdi, %r9
	jb	.Lrow

	vzeroupper
	ret

	.size	trmv, .-trmv
	.section	.note.GNU-stack,"",@progbits
