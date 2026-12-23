	.text
	.globl	scal
	.type	scal, @function
# void scal(long n, double a, double *x)
#   %rdi = n, %xmm0 = a, %rsi = x
scal:
	movq	%rdi, %rax
	shrq	$2, %rax		# %rax = n >> 2  (full 4-wide vector iterations)
	movq	%rdi, %rdx
	andq	$3, %rdx		# %rdx = n & 3   (scalar remainder)

	vbroadcastsd	%xmm0, %ymm0	# %ymm0 = [a, a, a, a] (AVX2)

	testq	%rax, %rax
	je	.Lremainder		# n < 4: skip vector loop

	.p2align	4
.Lvecloop:
	vmovupd	(%rsi), %ymm1		# load 4 doubles (unaligned-safe)
	vmulpd	%ymm0, %ymm1, %ymm1	# ymm1 = a * x[i..i+3]
	vmovupd	%ymm1, (%rsi)		# store back in place
	addq	$32, %rsi		# advance 4 doubles
	decq	%rax
	jne	.Lvecloop

.Lremainder:
	testq	%rdx, %rdx
	je	.Ldone			# n multiple of 4: nothing left

	.p2align	4
.Lscalloop:
	vmovsd	(%rsi), %xmm1		# load one double
	vmulsd	%xmm1, %xmm0, %xmm1	# xmm1 = a * x[i]
	vmovsd	%xmm1, (%rsi)		# store back in place
	addq	$8, %rsi		# advance 1 double
	decq	%rdx
	jne	.Lscalloop

.Ldone:
	vzeroupper			# clear upper YMM state before returning
	ret
	.size	scal, .-scal
	.section	.note.GNU-stack,"",@progbits
