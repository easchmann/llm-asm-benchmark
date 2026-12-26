	.text
	.globl axpy
	.type axpy, @function

axpy:
	# rdi = n, rsi = x, rdx = y, xmm0 = a

	# Compute rax = n & -4 (largest multiple of 4 <= n)
	leaq	-4(%rdi), %rax
	andq	%rax, %rax

	# Set up vector loop counter: number of 4-element chunks
	movq	%rax, %rcx
	shrq	$2, %rcx

	# Broadcast a to ymm0
	# Move a from xmm0 to xmm1
	movapd	%xmm0, %xmm1
	# Shuffle to broadcast the low double to both halves of xmm1
	shufpd	$0, %xmm1, %xmm1
	# Insert xmm1 into the upper 128 bits of ymm0
	movapd	%xmm1, %xmm0	# Ensure xmm0 has a in both halves (redundant but safe)
	vinsertf128 $1, %xmm1, %xmm1, %ymm0

	# Vector loop: process 4 elements at a time
.Lvector_loop:
	testq	%rcx, %rcx
	je	.Lvector_done

	# Load 4 doubles from x
	vmovupd	(%rsi), %ymm1

	# Multiply by a (broadcast in ymm0)
	vmulpd	%ymm0, %ymm1, %ymm1

	# Add 4 doubles from y
	vaddpd	(%rdx), %ymm1, %ymm1

	# Store result back to y
	vmovupd	%ymm1, (%rdx)

	# Advance pointers
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx

	jmp	.Lvector_loop

.Lvector_done:
	# Scalar loop: process remaining elements one at a time
	# Number of scalar elements is n - (n & -4) = n & 3
	movq	%rdi, %r8
	andq	$3, %r8

.Lscalar_loop:
	testq	%r8, %r8
	je	.Ldone

	# Load x[i] into xmm1
	movsd	(%rsi), %xmm1

	# Multiply by a (using scalar multiply)
	mulsd	%xmm0, %xmm1

	# Add y[i]
	addsd	(%rdx), %xmm1

	# Store back to y[i]
	movsd	%xmm1, (%rdx)

	# Advance pointers
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%r8

	jmp	.Lscalar_loop

.Ldone:
	vzeroupper
	ret

	.size axpy, .-axpy
