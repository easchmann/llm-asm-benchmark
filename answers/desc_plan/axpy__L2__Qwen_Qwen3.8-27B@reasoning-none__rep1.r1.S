	.globl axpy
	.text
	.p2align 4

axpy:
	# Arguments (System V AMD64):
	#   %rdi  = n
	#   %xmm0 = a
	#   %rsi  = x pointer
	#   %rdx  = y pointer

	# Copy n into %rax for counting
	mov	%rdi, %rax

	# Copy pointers into working registers
	mov	%rsi, %r8      # %r8 = current x pointer
	mov	%rdx, %r9      # %r9 = current y pointer

	# If n == 0, just return (spec says n >= 1, but be safe)
	cmp	$0, %rax
	jle	.Ldone

	# Main loop: process 4 doubles at a time using AVX (256-bit)
.Lmain_loop:
	cmp	$4, %rax
	jl	.Ltail_loop

	# Broadcast a to all 4 lanes of a YMM register
	vbroadcastsd	%xmm0, %ymm1

	# Load 4 doubles from x
	vmovupd	(%r8), %ymm0

	# Compute a * x
	vmulpd	%ymm0, %ymm1, %ymm2

	# Load 4 doubles from y
	vmovupd	(%r9), %ymm3

	# Compute a*x + y
	vaddpd	%ymm2, %ymm3, %ymm2

	# Store result back to y
	vmovupd	%ymm2, (%r9)

	# Advance pointers and decrement count
	add	$32, %r8
	add	$32, %r9
	sub	$4, %rax

	cmp	$4, %rax
	jge	.Lmain_loop

.Ltail_loop:
	# Scalar tail for remaining 1-3 elements
	# While rax > 0
	cmp	$0, %rax
	jle	.Ldone

	# Load one double from x
	vmovsd	(%r8), %xmm4

	# Multiply by a
	vmulsd	%xmm0, %xmm4, %xmm4

	# Load one double from y
	vmovsd	(%r9), %xmm5

	# Add: a*x + y
	vaddsd	%xmm4, %xmm5, %xmm5

	# Store to y
	vmovsd	%xmm5, (%r9)

	# Advance pointers and decrement
	add	$8, %r8
	add	$8, %r9
	dec	%rax

	cmp	$0, %rax
	jg	.Ltail_loop

.Ldone:
	vzeroupper
	ret
