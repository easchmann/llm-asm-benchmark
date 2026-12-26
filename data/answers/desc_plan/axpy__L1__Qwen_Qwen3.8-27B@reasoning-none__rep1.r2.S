	.text
	.globl axpy
	.type axpy, @function
	.p2align 4

axpy:
	# Arguments (System V AMD64):
	#   %rdi = n
	#   %xmm0 = a
	#   %rsi = x (const double*)
	#   %rdx = y (double*)

	# Count of elements remaining
	movq	%rdi, %rcx

	# Broadcast scalar 'a' into %ymm2 (all 4 lanes) for vector multiply
	vbroadcastsd	%xmm0, %ymm2

	# ---------------------------------------------------------------
	# Vector main loop: 4 doubles per iteration
	# ---------------------------------------------------------------
	cmpq	$4, %rcx
	jb	scalar_start

vector_loop:
	vmovupd	(%rsi), %ymm0		# load 4 x[i]
	vmovupd	(%rdx), %ymm1		# load 4 y[i]
	vmulpd	%ymm2, %ymm0, %ymm0		# a * x[i]
	vaddpd	%ymm1, %ymm0, %ymm0		# a * x[i] + y[i]
	vmovupd	%ymm0, (%rdx)		# store back to y

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rcx

	cmpq	$4, %rcx
	jae	vector_loop

	# ---------------------------------------------------------------
	# Scalar tail: process remaining 0–3 elements
	# ---------------------------------------------------------------
scalar_start:
	testq	%rcx, %rcx
	je	done

	# Handle 3rd element if present
	cmpq	$3, %rcx
	jb	tail2

	# element offset 24 (index 2)
	movsd	24(%rsi), %xmm3
	mulsd	%xmm0, %xmm3
	addsd	24(%rdx), %xmm3
	movsd	%xmm3, 24(%rdx)
	leaq	24(%rsi), %rsi
	leaq	24(%rdx), %rdx
	subq	$3, %rcx

tail2:
	# Handle 2nd element if present
	testq	%rcx, %rcx
	je	done

	# element offset 8 (index 1)
	movsd	8(%rsi), %xmm3
	mulsd	%xmm0, %xmm3
	addsd	8(%rdx), %xmm3
	movsd	%xmm3, 8(%rdx)
	leaq	8(%rsi), %rsi
	leaq	8(%rdx), %rdx
	subq	$2, %rcx

	# Handle 1st element if present
	testq	%rcx, %rcx
	je	done

	# element offset 0 (index 0)
	movsd	(%rsi), %xmm3
	mulsd	%xmm0, %xmm3
	addsd	(%rdx), %xmm3
	movsd	%xmm3, (%rdx)

done:
	ret
	.size axpy, .-axpy
