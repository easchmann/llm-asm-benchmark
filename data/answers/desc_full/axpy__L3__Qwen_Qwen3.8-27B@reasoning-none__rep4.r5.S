# axpy: void axpy(long n, double a, const double *x, double *y)
# x86-64 Linux System V calling convention
# %rdi = n
# %rsi = a (passed as double in xmm0 per System V)
# %rdx = x
# %rcx = y

	.text
	.globl axpy
	.type axpy, @function

axpy:
	# Save callee-saved registers we will use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Load arguments
	movq	%rdi, %r12		# r12 = n
	movq	%rdx, %r13		# r13 = x
	movq	%rcx, %r14		# r14 = y

	# Load a as a double (passed in xmm0)
	vmovsd	%xmm0, %xmm1	# xmm1 = a

	# Broadcast a into all 4 lanes of ymm0
	vbroadcastsd	%xmm1, %ymm0	# ymm0 = [a, a, a, a]

	# Process in chunks of 4 doubles at a time using AVX2
	# Compute how many groups of 4 we can process
	movq	%r12, %rbx
	shrq	$2, %rbx		# rbx = n / 4

	# Process rbx groups of 4
	movq	%rbx, %r15
	cmpq	$0, %r15
	je	.Lremainder_start

.Lavx2_loop:
	vmovupd	0(%r13), %ymm1	# ymm1 = x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1	# ymm1 = a * x[i..i+3]
	vaddpd	0(%r14), %ymm1, %ymm1	# ymm1 = y[i..i+3] + a*x[i..i+3]
	vmovupd	%ymm1, 0(%r14)		# store back
	addq	$32, %r13		# x += 4 doubles = 32 bytes
	addq	$32, %r14		# y += 4 doubles = 32 bytes
	decq	%r15
	jnz	.Lavx2_loop

.Lremainder_start:
	# Now handle remainder: n % 4 elements remain
	movq	%r12, %r15		# r15 = n
	andq	$3, %r15		# r15 = n & 3 (remainder: 0, 1, 2, or 3)
	cmpq	$0, %r15
	je	.Ldone

	# Handle remainder with scalar
.Lremainder_loop:
	vmovsd	0(%r13), %xmm1	# xmm1 = x[i]
	vmulsd	%xmm1, %xmm0, %xmm1	# xmm1 = a * x[i]
	vaddsd	0(%r14), %xmm1, %xmm1	# xmm1 = y[i] + a*x[i]
	vmovsd	%xmm1, 0(%r14)		# y[i] = xmm1
	addq	$8, %r13			# x += 1 double = 8 bytes
	addq	$8, %r14			# y += 1 double = 8 bytes
	decq	%r15
	jnz	.Lremainder_loop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size axpy, .-axpy
