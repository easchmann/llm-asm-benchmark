.section .rodata
.align 32
const_three:
	.double 3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	# Convert tsteps to half-step count (2 per step)
	shl	$1, %rdi			# rdi = 2 * tsteps

	# r9 = n - 1 (end of interior, exclusive for scalar loop)
	mov	%rsi, %r9
	dec	%r9

	# r8 = 1 + ((n-2) & -4) (first index after vectorizable region)
	mov	%rsi, %r8
	sub	$2, %r8			# n-2
	and	$-4, %r8		# (n-2) & -4
	inc	%r8			# 1 + ((n-2) & -4)

	# Broadcast 3.0 to ymm2 for vector division
	vbroadcastsd	const_three(%rip), %ymm2

	# Main half-step loop
.Lhalf_step:
	# Vectorized part: i = 1, 5, 9, ... while i < r8
	mov	$1, %rax
.Lvec_loop:
	cmp	%r8, %rax
	jge	.Lvec_done

	# Load three overlapping vectors: src[i-1..i+2], src[i..i+3], src[i+1..i+4]
	vmovupd	-8(%rdx,%rax,8), %ymm0		# src[i-1] .. src[i+2]
	vmovupd	(%rdx,%rax,8), %ymm1		# src[i]   .. src[i+3]
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%rdx,%rax,8), %ymm1		# src[i+1] .. src[i+4]
	vaddpd	%ymm1, %ymm0, %ymm0
	vdivpd	%ymm2, %ymm0, %ymm0		# divide by 3.0
	vmovupd	%ymm0, (%rcx,%rax,8)		# store to dst[i] .. dst[i+3]

	add	$4, %rax
	jmp	.Lvec_loop
.Lvec_done:

	# Scalar remainder: i from current rax (>= r8) to r9-1 (i < n-1)
.Lscalar_loop:
	cmp	%r9, %rax
	jge	.Lscalar_done

	movsd	-8(%rdx,%rax,8), %xmm0		# src[i-1]
	movsd	(%rdx,%rax,8), %xmm1		# src[i]
	addsd	%xmm1, %xmm0
	movsd	8(%rdx,%rax,8), %xmm1		# src[i+1]
	addsd	%xmm1, %xmm0
	divsd	const_three(%rip), %xmm0	# divide by 3.0
	movsd	%xmm0, (%rcx,%rax,8)		# dst[i]

	inc	%rax
	jmp	.Lscalar_loop
.Lscalar_done:

	# Swap source and destination pointers for next half-step
	xchg	%rdx, %rcx

	dec	%rdi
	jnz	.Lhalf_step

	vzeroupper
	ret
.size jacobi1d, .-jacobi1d
