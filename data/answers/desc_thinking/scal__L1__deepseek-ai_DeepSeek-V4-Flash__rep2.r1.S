	.text
	.globl scal
	.type scal, @function

scal:
	# System V: rdi = n, rsi = a (double), rdx = x (pointer)
	# a is passed in xmm0 (low 64 bits)
	
	# Broadcast a into all lanes of ymm0
	# vbroadcastsd ymm, xmm (register form, AVX2)
	vbroadcastsd %xmm0, %ymm0

	# If n < 4, go to scalar loop
	cmpq	$4, %rdi
	jl	.Lscalar

	# Compute end pointer: rcx = x + n*8
	leaq	(%rdx,%rdi,8), %rcx

	# Main vectorized loop: process 4 doubles at a time (32 bytes)
.Lloop4:
	cmpq	%rcx, %rdx
	jae	.Lpost4

	vmovupd	(%rdx), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx)

	addq	$32, %rdx
	jmp	.Lloop4

.Lpost4:
	# Handle remaining 1-3 elements scalar
	# rdx points to first remaining element, rcx is end
	# Number of remaining = (rcx - rdx) / 8
	# Just loop scalar
	jmp	.Lscalar_loop

.Lscalar:
	# n < 4 case: compute end pointer
	leaq	(%rdx,%rdi,8), %rcx

.Lscalar_loop:
	cmpq	%rcx, %rdx
	jae	.Ldone
	movsd	(%rdx), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%rdx)
	addq	$8, %rdx
	jmp	.Lscalar_loop

.Ldone:
	vzeroupper
	ret

	.size scal, .-scal
