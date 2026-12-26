# void scal(long n, double a, double *x)
# System V ABI: n in %rdi, a in %xmm0, x in %rsi

	.text
	.globl scal
	.type scal, @function
scal:
	movq	%rdi, %rcx		# rcx = n (loop count)
	cmpq	$0, %rcx
	jle	.Lend			# if n <= 0, nothing to do

	# Load 'a' into a register we can broadcast
	# We'll use AVX2 for vectorized processing
	# First, handle any unaligned start? x is double*, so 8-byte aligned.
	# AVX 256-bit operations work on 32-byte aligned for full efficiency,
	# but unaligned loads/stores are fine too.

	# Broadcast a into all 4 lanes of a YMM register
	vbroadcastsd	%xmm0, %ymm0	# ymm0 = [a, a, a, a]

	movq	%rsi, %rdi		# rdi = pointer to x

.Lloop_check:
	cmpq	$4, %rcx
	jl	.Ltail			# if remaining < 4, go to tail

	# Process 4 doubles at a time using AVX2 (256-bit)
	vmovupd	(%rdi), %ymm1	# load 4 doubles from x
	vmulpd	%ymm0, %ymm1, %ymm1	# multiply by a
	vmovupd	%ymm1, (%rdi)		# store back
	addq	$32, %rdi			# advance pointer by 32 bytes
	subq	$4, %rcx			# decrement count by 4
	jmp	.Lloop_check

.Ltail:
	# Handle remaining 0-3 elements
	cmpq	$0, %rcx
	je	.Lend

	# Process one element
	vmovsd	(%rdi), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi)
	addq	$8, %rdi
	subq	$1, %rcx
	cmpq	$0, %rcx
	je	.Lend

	# Process second element
	vmovsd	(%rdi), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi)
	addq	$8, %rdi
	subq	$1, %rcx
	cmpq	$0, %rcx
	je	.Lend

	# Process third element
	vmovsd	(%rdi), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi)
	addq	$8, %rdi

.Lend:
	vzeroupper
	ret
	.size scal, .-scal

	.section .note.GNU-stack,"",@progbits
