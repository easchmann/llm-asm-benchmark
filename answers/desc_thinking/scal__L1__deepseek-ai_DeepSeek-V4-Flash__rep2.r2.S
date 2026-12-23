	.text
	.globl scal
	.type scal, @function

scal:
	# System V: rdi = n, rsi = a (double), rdx = x (pointer)
	# a is passed in xmm0 (low 64 bits)
	
	# Broadcast a into all lanes of ymm0
	vbroadcastsd %xmm0, %ymm0

	# If n < 4, go to scalar loop directly
	cmpq	$4, %rdi
	jl	.Lscalar

	# Main vectorized loop: process 4 doubles at a time
	# We'll keep a count-based loop to avoid pointer math issues
	movq	%rdi, %r8	# save n
	movq	%rdx, %r9	# save x pointer
	
	xorq	%rcx, %rcx	# i = 0
	
.Lloop4:
	# Check if i+4 <= n
	leaq	4(%rcx), %rax
	cmpq	%r8, %rax
	jg	.Lpost4
	
	# Process 4 elements at x + i*8
	leaq	(%r9,%rcx,8), %r10
	vmovupd	(%r10), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r10)
	
	addq	$4, %rcx
	jmp	.Lloop4

.Lpost4:
	# Remaining elements: from i to n-1
	cmpq	%r8, %rcx
	jge	.Ldone

.Lscalar_loop:
	leaq	(%r9,%rcx,8), %r10
	movsd	(%r10), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%r10)
	incq	%rcx
	cmpq	%r8, %rcx
	jl	.Lscalar_loop
	jmp	.Ldone

.Lscalar:
	# n < 4: scalar loop from 0 to n-1
	xorq	%rcx, %rcx
	jmp	.Lscalar_loop

.Ldone:
	vzeroupper
	ret

	.size scal, .-scal
