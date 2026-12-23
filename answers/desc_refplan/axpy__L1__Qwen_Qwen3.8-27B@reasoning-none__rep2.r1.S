	.text
	.globl axpy
	.type axpy, @function

axpy:
	# rdi = n, rsi = x, rdx = y, xmm0 = a (System V)
	# Only caller-saved registers used; no stack frame needed.

	# Save n for later use
	movq	%rdi, %r10          # r10 = n

	# Round n down to a multiple of 4
	movq	%rdi, %rax
	andq	$-4, %rax           # rax = n & -4

	# Broadcast a (in xmm0) to all 4 lanes of ymm0
	vbroadcastsd %xmm0, %ymm0

	# Pointer to x
	leaq	(%rsi), %rcx

	# Pointer to y
	movq	%rdx, %r8

	# Number of vector iterations
	shr	$2, %rax            # rax = (n & -4) / 4 = vec_count

	# If no vector iterations, skip to scalar part
	testq	%rax, %rax
	je	.Lscalar_start

.Lvec_loop:
	# Load 4 doubles from x
	vmovupd	(%rcx), %ymm1
	# Multiply by a
	vmulpd	%ymm0, %ymm1, %ymm1
	# Add 4 doubles from y
	vaddpd	(%r8), %ymm1, %ymm1
	# Store back to y
	vmovupd	%ymm1, (%r8)

	# Advance pointers by 32 bytes (4 doubles)
	addq	$32, %rcx
	addq	$32, %r8

	# Decrement loop counter
	decq	%rax
	jnz	.Lvec_loop

.Lscalar_start:
	# Compute number of remaining scalar elements
	# Already processed (n & -4) elements, so remaining = n - (n & -4) = n % 4
	movq	%r10, %rax          # rax = n
	andq	$-4, %rax           # rax = n & -4
	subq	%rax, %r10          # r10 = n - (n & -4) = n % 4 = scalar count

	# If no scalar elements, skip to done
	testq	%r10, %r10
	je	.Ldone

.Lscalar_loop:
	# Load x[i] and y[i]
	movsd	(%rcx), %xmm1
	movsd	(%r8), %xmm2
	# Compute a * x[i] + y[i]
	mulsd	%xmm0, %xmm1
	addsd	%xmm2, %xmm1
	# Store back to y[i]
	movsd	%xmm1, (%r8)

	# Advance pointers by 8 bytes (1 double)
	addq	$8, %rcx
	addq	$8, %r8

	# Decrement scalar count
	decq	%r10
	jnz	.Lscalar_loop

.Ldone:
	vzeroupper
	ret

	.size axpy, .-axpy
