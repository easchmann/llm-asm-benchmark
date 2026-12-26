# scal(long n, double a, double *x)
# System V AMD64: n -> RDI, a -> XMM0 (low 64 bits), x -> RSI
# Computes: x[i] = a * x[i] for i in [0, n)
# Uses AVX/AVX2 (256-bit) for the main loop, scalar double for the tail.

	.text
	.globl scal
	.type	sc, @function
scal:
	# Broadcast a into all lanes of YMM0 (AVX2 register-source broadcast).
	# Low lane still holds a, so XMM0 remains usable in the scalar tail.
	vbroadcastsd	%xmm0, %ymm0

.Lmain_loop:
	cmpq	$4, %rdi		# while (n_remaining >= 4)
	jl	.Ltail
	vmovupd	(%rsi), %ymm1		# load 4 doubles (unaligned)
	vmulpd	%ymm0, %ymm1, %ymm1	# multiply
	vmovupd	%ymm1, (%rsi)		# store back (unaligned)
	addq	$32, %rsi		# advance by 4 doubles
	subq	$4, %rdi		# consume 4 elements
	jmp	.Lmain_loop

.Ltail:
	testq	%rdi, %rdi
	je	.Ldone
	vmovsd	(%rsi), %xmm1		# load one double
	vmulsd	%xmm0, %xmm1, %xmm1	# multiply
	vmovsd	%xmm1, (%rsi)		# store back
	addq	$8, %rsi		# advance by one double
	decq	%rdi
	jmp	.Ltail

.Ldone:
	vzeroupper
	ret
	.size	sc, .-scal
