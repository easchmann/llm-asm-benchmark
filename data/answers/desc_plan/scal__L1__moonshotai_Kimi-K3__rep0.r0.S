	.text
	.globl	scal
	.type	scal, @function
# void scal(long n /* rdi */, double a /* xmm0 */, double *x /* rsi */)
scal:
	vbroadcastsd	%xmm0, %ymm0		# ymm0 = [a, a, a, a]
	movq	%rdi, %rcx
	shrq	$2, %rcx			# rcx = floor(n/4)
	movq	%rdi, %rdx
	andq	$3, %rdx			# rdx = n % 4

	testq	%rcx, %rcx
	je	.Ltail
	.p2align 4
.Lloop:						# 4 doubles per iteration
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi)
	addq	$32, %rsi
	decq	%rcx
	jne	.Lloop

.Ltail:						# handle n % 4 leftovers
	testq	$2, %rdx
	je	.Lrem1
	vmovupd	(%rsi), %xmm1			# 2 doubles
	vmulpd	%xmm0, %xmm1, %xmm1
	vmovupd	%xmm1, (%rsi)
	addq	$16, %rsi
.Lrem1:
	testq	$1, %rdx
	je	.Ldone
	vmovsd	(%rsi), %xmm1			# 1 double
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi)
.Ldone:
	vzeroupper
	ret
	.size	scal, .-scal
	.section	.note.GNU-stack,"",@progbits
