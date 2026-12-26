	.text
	.globl	scal
	.type	scal, @function
scal:
	# n in %rdi, a in %xmm0, x in %rsi
	movq	%rdi, %rax
	shrq	$2, %rax			# q = n / 4 (full 4-double groups)
	movq	%rdi, %rcx
	andl	$3, %ecx			# r = n % 4 (leftover elements)
	vbroadcastsd	%xmm0, %ymm0		# ymm0 = {a, a, a, a}

	testq	%rax, %rax
	je	.Lrem
.Lvec:						# 4 doubles per iteration
	vmulpd	(%rsi), %ymm0, %ymm1		# unaligned 256-bit load folded in
	vmovupd	%ymm1, (%rsi)
	addq	$32, %rsi			# advance by 4 doubles
	decq	%rax
	jne	.Lvec

.Lrem:
	testq	%rcx, %rcx
	je	.Ldone
.Lscalar:					# 0..3 leftover elements
	vmulsd	(%rsi), %xmm0, %xmm1
	vmovsd	%xmm1, (%rsi)
	addq	$8, %rsi			# advance by 1 double
	decq	%rcx
	jne	.Lscalar

.Ldone:
	vzeroupper
	ret
	.size	scal, .-scal
	.section	.note.GNU-stack,"",@progbits
