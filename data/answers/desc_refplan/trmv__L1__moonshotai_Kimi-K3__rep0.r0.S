	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	leaq	0(,%rdi,8), %rax	# rax = row stride in bytes (8*n)
	xorl	%r8d, %r8d		# i = 0

.Lrow:
	leaq	1(%r8), %r10		# r10 = i + 1 = used entries in row i
	movq	%r10, %r11
	andq	$-4, %r11		# r11 = (i + 1) rounded down to multiple of 4

	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator
	xorl	%r9d, %r9d		# j = 0

.Lvec:
	cmpq	%r11, %r9
	jae	.Lvecdone
	vmovupd	(%rsi,%r9,8), %ymm1	# L[i][j..j+3]
	vmulpd	(%rdx,%r9,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r9
	jmp	.Lvec

.Lvecdone:
	# horizontal sum of the four lanes of ymm0 into xmm0 (low)
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# scalar remainder: j from r11 up to i (j < i+1)
.Lscalar:
	cmpq	%r10, %r9
	jae	.Lscalardone
	vmovsd	(%rsi,%r9,8), %xmm1
	vmulsd	(%rdx,%r9,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r9
	jmp	.Lscalar

.Lscalardone:
	vmovsd	%xmm0, (%rcx,%r8,8)	# y[i] = sum
	addq	%rax, %rsi		# advance L to next row
	incq	%r8
	cmpq	%rdi, %r8
	jb	.Lrow

	vzeroupper
	ret
	.size	trmv, .-trmv
	.section .note.GNU-stack,"",@progbits
