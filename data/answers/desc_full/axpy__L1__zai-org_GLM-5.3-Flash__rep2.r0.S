# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i]
# GNU assembler, AT&T syntax, System V AMD64 ABI

	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	# Inputs:
	#   %rdi = n
	#   %xmm0 = a
	#   %rsi = x
	#   %rdx = y

	# Broadcast a into all lanes of %ymm1
	vbroadcastsd	%xmm0, %ymm1

	# r8 = number of elements processed in the vector loop (largest multiple of 4)
	movq	%rdi, %r8
	andq	$-4, %r8

	# Stop pointer for the vector part of x
	leaq	(%rsi,%r8,8), %r11

	# Working pointers
	movq	%rsi, %r9		# xp
	movq	%rdx, %r10		# yp

.Lvec_loop:
	cmpq	%r11, %r9
	jae	.Lscalar_part
	vmovupd	(%r9), %ymm2
	vmovupd	(%r10), %ymm3
	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r10)
	addq	$32, %r9
	addq	$32, %r10
	jmp	.Lvec_loop

.Lscalar_part:
	# Remaining elements: n - r8, starting at offset r8
	movq	%rdi, %rcx
	subq	%r8, %rcx
	testq	%rcx, %rcx
	je	.Ldone
	leaq	(%rsi,%r8,8), %r9	# xp for remainder
	leaq	(%rdx,%r8,8), %r10	# yp for remainder

.Lscalar_loop:
	vmovsd	(%r9), %xmm2
	vmulsd	%xmm2, %xmm0, %xmm2
	vaddsd	(%r10), %xmm2, %xmm2
	vmovsd	%xmm2, (%r10)
	addq	$8, %r9
	addq	$8, %r10
	decq	%rcx
	jnz	.Lscalar_loop

.Ldone:
	vzeroupper
	ret

	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
