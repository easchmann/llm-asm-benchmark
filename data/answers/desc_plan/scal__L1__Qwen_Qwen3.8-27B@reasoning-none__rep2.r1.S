	.file	"scal.s"
	.text
	.globl	scal
	.type	scal, @function
scal:
	# System V AMD64 ABI:
	# rdi = n (long)
	# xmm0 = a (double)
	# rsi = x (double *)
	#
	# We will use:
	# r10 = remaining count
	# rsi = current pointer (caller-saved, safe to modify)
	# ymm0 = broadcast of a (for vector multiply)
	# ymm1/xmm1 = temp vector/scalar

	movq		%rdi, %r10		# r10 = n
	vmovddup	%xmm0, %ymm0		# broadcast a to all 4 lanes of ymm0

	# Main loop: process 4 doubles at a time (256-bit AVX)
.Lloop:
	cmpq		$4, %r10
	jl		.Lrem			# if n < 4, jump to remainder

	vmovupd	(%rsi), %ymm1		# load 4 doubles (unaligned)
	vmulpd	%ymm0, %ymm1, %ymm1	# multiply each lane by a
	vmovupd	%ymm1, (%rsi)		# store back
	addq		$32, %rsi		# advance pointer by 32 bytes (4 * 8)
	subq		$4, %r10		# decrease count by 4
	cmpq		$4, %r10
	jge		.Lloop

	# Remainder handling: process 1-3 remaining elements
.Lrem:
	testq	%r10, %r10
	jz		.Lend

.Lrem_loop:
	movsd	(%rsi), %xmm1		# load 1 double
	mulsd	%xmm0, %xmm1		# multiply by a
	movsd	%xmm1, (%rsi)		# store back
	addq		$8, %rsi		# advance pointer by 8 bytes
	decq		%r10
	jnz		.Lrem_loop

.Lend:
	ret
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
