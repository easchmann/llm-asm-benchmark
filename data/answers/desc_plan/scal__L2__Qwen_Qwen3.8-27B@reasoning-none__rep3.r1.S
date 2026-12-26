	.text
	.globl scal
	.p2align 4

scal:
	# rcx = n
	# rdi = x
	# xmm0 = a

	# Broadcast a from xmm0 to ymm1
	# xmm0 contains a in low 64 bits
	# We want ymm1 = {a, a, a, a}

	# Step 1: Move a to xmm1 (low 64 bits)
	vmovsd	xmm1, xmm0
	# Step 2: Broadcast low 64 bits of xmm1 to both 64-bit lanes of xmm1
	# vshufpd with imm8=0: dest[0]=src1[0], dest[1]=src2[0]
	# Since src1=src2=xmm1, both lanes get xmm1[0]
	vshufpd	xmm1, xmm1, 0
	# Step 3: Put xmm1 into upper 128 bits of ymm1
	vinsertf128	ymm1, ymm0, xmm1, 4
	# Step 4: Put xmm1 into lower 128 bits of ymm1
	vinsertf128	ymm1, ymm1, xmm1, 0
	# Now ymm1 = {a, a, a, a}

	# Check if we have at least 4 elements for the vector loop
	cmp	$4, %rcx
	jl	.Ltail

.Lmain_loop:
	vmovupd	ymm2, (%rdi)
	vmulpd	ymm2, ymm2, ymm1
	vmovupd	(%rdi), ymm2
	add	$32, %rdi
	sub	$4, %rcx
	cmp	$4, %rcx
	jge	.Lmain_loop

.Ltail:
	# Process remaining 0, 1, 2, or 3 elements
	cmp	$0, %rcx
	je	.Ldone

.Ltail_loop:
	vmovsd	xmm3, (%rdi)
	vmulsd	xmm3, xmm3, xmm0
	vmovsd	(%rdi), xmm3
	add	$8, %rdi
	sub	$1, %rcx
	cmp	$0, %rcx
	jne	.Ltail_loop

.Ldone:
	ret
