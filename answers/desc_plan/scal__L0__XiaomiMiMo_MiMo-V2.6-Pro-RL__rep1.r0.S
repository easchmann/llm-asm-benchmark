	.text
	.globl	scal
	.type	scal, @function
scal:
	# System V AMD64: %rdi = n, %xmm0 = a, %rsi = x
	# Caller-saved registers only; no stack, no memory except x[].

	vbroadcastsd	%xmm0, %ymm1		# ymm1 = [a,a,a,a]; xmm1 = [a,a]

	movq	%rdi, %rdx
	andq	$-4, %rdx		# rdx = vlimit = n & ~3  (4*floor(n/4))
	xorl	%ecx, %ecx		# rcx = i = 0 (element index)

	testq	%rdx, %rdx
	jz	.Ltail			# n < 4: nothing to do in the vector loop

	.p2align 4
.Lloop:
	# 4 doubles per iteration, unaligned 256-bit access at x + 8*i
	vmulpd	(%rsi,%rcx,8), %ymm1, %ymm2	# ymm2 = [a,a,a,a] * x[i..i+3]
	vmovupd	%ymm2, (%rsi,%rcx,8)		# x[i..i+3] = ymm2
	addq	$4, %rcx
	cmpq	%rdx, %rcx
	jb	.Lloop
	# after the loop: rcx == vlimit

.Ltail:
	# remaining elements: n & 3, at indices vlimit .. n-1
	testq	$2, %rdi
	jz	.Lone
	vmulpd	(%rsi,%rcx,8), %xmm1, %xmm2	# 2 doubles: x[i..i+1]
	vmovupd	%xmm2, (%rsi,%rcx,8)
	addq	$2, %rcx

.Lone:
	testq	$1, %rdi
	jz	.Ldone
	vmulsd	(%rsi,%rcx,8), %xmm0, %xmm2	# 1 double: x[i]
	vmovsd	%xmm2, (%rsi,%rcx,8)

.Ldone:
	vzeroupper
	ret
	.size	scal, .-scal

	.section .note.GNU-stack,"",@progbits
