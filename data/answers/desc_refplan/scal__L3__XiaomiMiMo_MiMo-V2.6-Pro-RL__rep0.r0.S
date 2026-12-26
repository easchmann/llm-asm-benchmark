	.text
	.globl	scal
	.type	scal, @function
scal:
	# rdi = n, rsi = x, xmm0 = a
	vbroadcastsd	%xmm0, %ymm0		# ymm0 = [a, a, a, a]; xmm0 lane 0 still = a

	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n & -4  (end of vector part)
	xorl	%ecx, %ecx			# i = 0

	.p2align 4
.Lvector:
	cmpq	%rax, %rcx
	jge	.Lscalar
	vmulpd	(%rsi,%rcx,8), %ymm0, %ymm1	# ymm1 = x[i..i+3] * a
	vmovupd	%ymm1, (%rsi,%rcx,8)		# x[i..i+3] = ymm1
	addq	$4, %rcx
	jmp	.Lvector

	.p2align 4
.Lscalar:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmulsd	(%rsi,%rcx,8), %xmm0, %xmm1	# xmm1 = x[i] * a
	vmovsd	%xmm1, (%rsi,%rcx,8)		# x[i] = xmm1
	incq	%rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper
	ret

	.size	scal, .-scal

	.section	.note.GNU-stack, "", @progbits
