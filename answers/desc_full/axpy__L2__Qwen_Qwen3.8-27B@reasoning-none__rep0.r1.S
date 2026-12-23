	.file	"axpy.S"
	.text
	.globl	axpy
	.type	axpy, @function
	.p2align 4
axpy:
	# System V AMD64 ABI:
	#   n:  long    -> rdi
	#   a:  double  -> xmm0
	#   x:  const double * -> rsi
	#   y:  double *       -> rdx
	#
	# We'll use AVX for vectorized processing where possible.
	# Handle the tail (n % 8) elements first (or last) with scalar or smaller vectors,
	# then process 8 doubles (64 bytes) per iteration with AVX YMM registers.
	#
	# Strategy:
	#   1. Handle the remainder (n mod 8) elements using scalar SSE2/AVX.
	#   2. Process the main loop with AVX (8 doubles per iteration).
	#
	# Registers used:
	#   rdi = n
	#   xmm0 = a
	#   rsi = x
	#   rdx = y
	#
	# We'll save callee-saved registers we modify: rbx, r12-r15

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save parameters into callee-saved registers
	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = x
	movq	%rdx, %r14		# r14 = y
	movsd	%xmm0, %xmm1	# xmm1 = a (copy to xmm1 so we can use xmm0 for other purposes)

	# Compute remainder and quotient
	movq	%r12, %rcx
	movq	%rcx, %rdx
	andq	$7, %rcx		# rcx = n % 8 (remainder)
	shrq	$3, %rdx		# rdx = n / 8 (number of 8-double chunks)

	# Advance pointers past the remainder (we'll process remainder last, or first?)
	# Let's process the remainder elements at the END (last elements).
	# So first process the main chunks, then the remainder.
	# Actually, let's process remainder first to keep main loop clean.
	# 
	# Alternative: process main loop first, then remainder.
	# Let's do: main loop for (n/8) chunks, then remainder.
	# But we need to advance x and y by n/8 * 8 = n - (n%8) elements.
	#
	# Let's save the current x, y for the remainder part.
	# Process main loop on the first (n - remainder) elements.
	# Then process the last 'remainder' elements.

	# Save pointers for remainder
	movq	%r13, %r15		# r15 = x_start (for remainder, we'll compute end later)
	movq	%r14, %rbx		# rbx = y_start

	# Advance x and y to the start of the remainder
	# remainder_start = start + (n - remainder) * 8 bytes
	# n - remainder = rdx * 8
	movq	%rdx, %rax
	shlq	$3, %rax		# rax = (n/8) * 8
	addq	%rax, %r13		# r13 now points to start of remainder in x
	addq	%rax, %r14		# r14 now points to start of remainder in y

	# Now r13 = x + (n - remainder), r14 = y + (n - remainder)
	# rcx = remainder (number of leftover elements)
	# rdx = number of 8-double chunks to process

	# Main loop: process rdx chunks of 8 doubles
	# For each chunk:
	#   y[i..i+7] = a * x[i..i+7] + y[i..i+7]
	#
	# Using AVX:
	#   vmovapd  ymm1, a (broadcast scalar a to all 8 lanes) - but we have a in xmm1
	#   We need to broadcast a to ymm registers.

	# Broadcast a to ymm0
	vbroadcastsd	%xmm1, %ymm0	# ymm0 = [a, a, a, a, a, a, a, a]

	# r13 = x pointer (to first chunk), r14 = y pointer (to first chunk)
	# Wait, we advanced r13 and r14 past the main chunks. We need the START of the main chunks.
	# Let me redo: save original x, y, then compute chunk pointers.

	# Let me restart the logic more carefully.

	movq	%r13, %r15		# r15 = x pointer (original)
	movq	%r14, %rbx		# rbx = y pointer (original)
	# r12 = n, rcx = remainder, rdx = number of 8-chunks

	# Pointer for main loop start: x, y
	# Pointer for remainder: x + rdx*8*8, y + rdx*8*8

	# Main loop on first rdx chunks
	movq	%rdx, %rcx		# loop counter for chunks (reuse rcx)
	movq	%r15, %r8		# r8 = x pointer for main loop
	movq	%rbx, %r9		# r9 = y pointer for main loop

	# ymm0 already has broadcast a

.Lmain_loop:
	testq	%rcx, %rcx
	jle	.Lmain_done

	vmovapd	(%r8), %ymm1		# ymm1 = x[0..7]
	vmulpd	%ymm0, %ymm1, %ymm2	# ymm2 = a * x[0..7]
	vmovapd	(%r9), %ymm3		# ymm3 = y[0..7]
	vaddpd	%ymm2, %ymm3, %ymm4	# ymm4 = a*x + y
	vmovapd	%ymm4, (%r9)		# store back
	addq	$64, %r8			# x += 8 doubles (64 bytes)
	addq	$64, %r9			# y += 8 doubles (64 bytes)
	decq	%rcx
	jne	.Lmain_loop

.Lmain_done:
	# Now process the remainder (rcx was overwritten, need to recompute)
	# rcx = n % 8
	movq	%r12, %rcx
	andq	$7, %rcx		# rcx = remainder

	# Pointers for remainder: x + (n - remainder), y + (n - remainder)
	# n - remainder = r12 - rcx
	movq	%r12, %rax
	subq	%rcx, %rax		# rax = n - remainder
	movq	%r15, %r8
	movq	%rbx, %r9
	shlq	$3, %rax
	addq	%rax, %r8		# r8 = x + (n - remainder) * 8
	addq	%rax, %r9		# r9 = y + (n - remainder) * 8

	# Process remainder elements one by one
.Lrem_loop:
	testq	%rcx, %rcx
	jle	.Ldone
	movsd	(%r8), %xmm2		# xmm2 = x[i]
	mulsd	%xmm1, %xmm2		# xmm2 = a * x[i]
	addsd	(%r9), %xmm2		# xmm2 = a*x[i] + y[i]
	movsd	%xmm2, (%r9)		# y[i] = xmm2
	addq	$8, %r8
	addq	$8, %r9
	decq	%rcx
	jne	.Lrem_loop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
