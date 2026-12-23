	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
	# rdi = n, rsi = x
	# Compute n & -4 for the vector loop bound
	movq	%rdi, %rcx
	movq	%rdi, %rax
	andq	$-4, %rax

	# Clear ymm0
	vxorps	%ymm0, %ymm0, %ymm0

	# Vector loop: process 4 doubles at a time
	# We need to check if rax > 0
	cmpq	$0, %rax
	jle	.Lscalar_loop

.Lvec_loop:
	# Load 4 doubles from x + 8*i
	# i is in rcx, so offset is 8*rcx
	movq	%rcx, %r8
	shlq	$3, %r8
	vmovupd	(%rsi,%r8), %ymm1
	vmulpd	%ymm1, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	# Increment rcx by 4
	addq	$4, %rcx

	# Decrement rax by 4
	subq	$4, %rax
	jg	.Lvec_loop

	# Reduce the four lanes of ymm0 into the low lane
	# ymm0 contains [s0, s1, s2, s3]
	# Add upper 128 bits to lower 128 bits
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0

	# Now xmm0 has [s0+s2, s1+s3]
	# Unpack and add
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0

.Lscalar_loop:
	cmpq	%rdi, %rcx
	jge	.Ldone_sqrt
	# Load x[rcx], square it, add to xmm0
	movq	%rcx, %r8
	shlq	$3, %r8
	vmovsd	(%rsi,%r8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %rcx
	jmp	.Lscalar_loop

.Ldone_sqrt:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret

	.size nrm2, .-nrm2
	.section .note.GNU-stack,"",@progbits
