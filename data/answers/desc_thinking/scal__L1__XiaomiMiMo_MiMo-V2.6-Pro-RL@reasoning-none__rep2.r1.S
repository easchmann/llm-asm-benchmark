	.text
	.globl scal
	.type scal, @function
scal:
	# Arguments under System V AMD64 ABI:
	#   rdi = n  (long)
	#   xmm0 = a (double)
	#   rsi = x (double *)

	# Broadcast scalar a to all four lanes of ymm0
	vbroadcastsd %xmm0, %ymm0

	# Compute number of full 256-bit (4-double) iterations: cnt = n / 4
	movq	%rdi, %rcx
	shrq	$2, %rcx		# rcx = n >> 2 (vector iterations)

	# Check if there are any full vector chunks to process
	testq	%rcx, %rcx
	jz	.L_scalar_tail

.L_vector_loop:
	# Load 4 doubles, multiply by a, store back
	vmovupd	(%rsi), %ymm1		# ymm1 = x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1	# ymm1 = a * x[i..i+3]
	vmovupd	%ymm1, (%rsi)		# x[i..i+3] = ymm1

	addq	$32, %rsi		# advance pointer by 4 doubles
	subq	$1, %rcx		# decrement remaining vector iterations
	jnz	.L_vector_loop

.L_scalar_tail:
	# Compute remaining elements: rem = n % 4
	movq	%rdi, %rcx
	andq	$3, %rcx		# rcx = n % 4 (remaining scalar elements)

	testq	%rcx, %rcx
	jz	.L_done

.L_scalar_loop:
	vmovsd	(%rsi), %xmm1		# xmm1 = x[i]
	vmulsd	%xmm0, %xmm1, %xmm1	# xmm1 = a * x[i] (uses lower 64 bits of ymm0/xmm0)
	vmovsd	%xmm1, (%rsi)		# x[i] = result

	addq	$8, %rsi		# advance pointer by 1 double
	subq	$1, %rcx		# decrement remaining scalar iterations
	jnz	.L_scalar_loop

.L_done:
	vzeroupper
	ret

	.size scal, .-scal

	.section .note.GNU-stack,"",@progbits
