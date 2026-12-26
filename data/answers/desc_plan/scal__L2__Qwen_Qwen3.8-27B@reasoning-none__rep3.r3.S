	.text
	.globl scal
	.p2align 4

scal:
	# rcx = n
	# rdi = x
	# xmm0 = a

	# Broadcast a from xmm0 to ymm1
	# We want ymm1 = {a, a, a, a}

	# Move a to xmm1
	vmovsd	%xmm0, %xmm1
	# Broadcast low 64 bits of xmm1 to both 64-bit lanes of xmm1
	vshufpd	$1, %xmm1, %xmm1
	# Put xmm1 into upper 128 bits of ymm1
	vinsertf128	$4, %xmm1, %ymm0, %ymm1
	# Put xmm1 into lower 128 bits of ymm1
	vinsertf128	$0, %xmm1, %ymm1, %ymm1
	# Now ymm1 = {a, a, a, a}

	# Check if we have at least 4 elements for the vector loop
	cmp	$4, %rcx
	jl	.Ltail

.Lmain_loop:
	vmovupd	(%rdi), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdi)
	add	$32, %rdi
	sub	$4, %rcx
	cmp	$4, %rcx
	jge	.Lmain_loop

.Ltail:
	# Process remaining 0, 1, 2, or 3 elements
	cmp	$0, %rcx
	je	.Ldone

.Ltail_loop:
	vmovsd	(%rdi), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, (%rdi)
	add	$8, %rdi
	sub	$1, %rcx
	cmp	$0, %rcx
	jne	.Ltail_loop

.Ldone:
	ret
