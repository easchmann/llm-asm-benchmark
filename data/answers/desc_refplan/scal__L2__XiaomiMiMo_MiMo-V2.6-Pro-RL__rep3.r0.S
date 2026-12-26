	.text
	.globl scal
	.type scal, @function
scal:
	# System V: n in rdi, a in xmm0, x in rsi
	vbroadcastsd %xmm0, %ymm0		# ymm0 = {a,a,a,a}; low lane stays a

	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n & -4 (vector end index)
	xorl	%ecx, %ecx			# i = 0
	testq	%rax, %rax
	jz	.Lscalar

	.p2align 4,,15
.Lvector:
	vmovupd	(%rsi,%rcx,8), %ymm1		# load x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1		# * a
	vmovupd	%ymm1, (%rsi,%rcx,8)		# store back in place
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvector

	.p2align 4,,15
.Lscalar:					# remaining 0..3 elements
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmulsd	(%rsi,%rcx,8), %xmm0, %xmm1	# xmm1 = x[i] * a  (xmm0 lane 0 == a)
	vmovsd	%xmm1, (%rsi,%rcx,8)
	incq	%rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper
	ret

	.size scal, .-scal

	.section .note.GNU-stack,"",@progbits
