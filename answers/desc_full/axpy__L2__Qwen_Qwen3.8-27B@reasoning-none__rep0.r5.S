	.file	"axpy.S"
	.text
	.globl	axpy
	.type	axpy, @function
	.p2align 4
axpy:
	# System V AMD64 ABI:
	#   n:  long    -> rdi
	#   a:  double  -> xmm0
	#   x:  const double * -> rsi
	#   y:  double *       -> rdx

	# Save callee-saved registers we will use
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%rbx
	pushq	%r15

	# Save parameters in callee-saved registers
	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = x
	movq	%rdx, %r14		# r14 = y
	movapd	%xmm0, %xmm1	# xmm1 = a

	# Compute remainder and quotient
	movq	%r12, %rcx
	movq	%rcx, %rdx
	andq	$7, %rcx		# rcx = n % 8
	shrq	$3, %rdx		# rdx = n / 8

	# Process main loop: rdx chunks of 8 doubles
	# r13 = x, r14 = y
	# Broadcast a to ymm0 for AVX operations
	vbroadcastsd	%xmm1, %ymm0	# ymm0 = [a, a, a, a, a, a, a, a]

	# Use rbx for x pointer, r15 for y pointer in main loop
	movq	%r13, %rbx		# rbx = x
	movq	%r14, %r15		# r15 = y
	movq	%rdx, %rcx		# rcx = loop counter

.Lmain_loop:
	testq	%rcx, %rcx
	jle	.Lmain_done
	vmovapd	(%rbx), %ymm1		# ymm1 = x[0..7]
	vmulpd	%ymm0, %ymm1, %ymm2	# ymm2 = a * x[0..7]
	vmovapd	(%r15), %ymm3		# ymm3 = y[0..7]
	vaddpd	%ymm2, %ymm3, %ymm4	# ymm4 = a*x + y
	vmovapd	%ymm4, (%r15)		# store back
	addq	$64, %rbx			# x += 8 doubles (64 bytes)
	addq	$64, %r15			# y += 8 doubles (64 bytes)
	decq	%rcx
	jne	.Lmain_loop

.Lmain_done:
	# Process remainder: last (n % 8) elements
	# rbx and r15 now point to the start of the remainder
	# (since the main loop advanced them by (n/8)*64 bytes)
	# r13, r14 still point to start of arrays, but rbx/r15 are at the remainder start

.Lrem_loop:
	testq	%rcx, %rcx
	jle	.Ldone
	movsd	(%rbx), %xmm2		# xmm2 = x[i]
	mulsd	%xmm1, %xmm2		# xmm2 = a * x[i]
	addsd	(%r15), %xmm2		# xmm2 = a*x[i] + y[i]
	movsd	%xmm2, (%r15)		# y[i] = xmm2
	addq	$8, %rbx
	addq	$8, %r15
	decq	%rcx
	jne	.Lrem_loop

.Ldone:
	# Restore callee-saved registers
	popq	%r15
	popq	%rbx
	popq	%r14
	popq	%r13
	popq	%r12
	ret
	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
