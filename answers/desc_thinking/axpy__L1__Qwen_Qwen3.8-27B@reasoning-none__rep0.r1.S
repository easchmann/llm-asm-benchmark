	.text
	.globl axpy
	.type axpy, @function

axpy:
	# System V ABI:
	# %rdi = n (long)
	# %xmm0 = a (double)
	# %rsi = x (const double *)
	# %rdx = y (double *)
	#
	# We need to compute y[i] = a * x[i] + y[i] for i in [0, n)

	movq	%rdi, %rcx		# save n in rcx

	# If n is small, do it all scalar
	cmpq	$4, %rcx
	jl	.Lscalar_only

	# Vectorized path: process 4 doubles at a time using YMM (256-bit)
	# First broadcast a to a YMM register
	vbroadcastsd	%xmm0, %ymm1	# ymm1 = [a, a, a, a]

.Lvec_loop:
	# Load 4 doubles from x
	vmovupd	(%rsi), %ymm2		# ymm2 = x[i..i+3]
	vmulpd	%ymm1, %ymm2, %ymm3	# ymm3 = a * x[i..i+3]
	vaddpd	(%rdx), %ymm3, %ymm4	# ymm4 = y[i..i+3] + a*x[i..i+3]
	vmovupd	%ymm4, (%rdx)		# store back to y

	addq	$32, %rsi			# x += 32
	addq	$32, %rdx			# y += 32
	subq	$4, %rcx			# n -= 4

	cmpq	$4, %rcx
	jge	.Lvec_loop

	# Handle remaining 0-3 elements with scalar
	jmp	.Ltail

.Lscalar_only:
	# Handle all elements with scalar (n < 4)
.Ltail:
	cmpq	$0, %rcx
	je	.Ldone

.Lscalar_loop:
	vmovsd	(%rsi), %xmm5
	vmulsd	%xmm0, %xmm5, %xmm6
	vaddsd	(%rdx), %xmm6, %xmm7
	vmovsd	%xmm7, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	cmpq	$0, %rcx
	jne	.Lscalar_loop

.Ldone:
	ret

	.size axpy, .-axpy
	.ident "GCC: (x86_64) 12.0.0"
