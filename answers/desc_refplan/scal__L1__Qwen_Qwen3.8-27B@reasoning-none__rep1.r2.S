	.text
	.globl scal
	.type scal, @function
scal:
	# rdi = n, rsi = x, xmm0 = a

	# n >= 1 guaranteed, but handle edge case
	cmpq $0, %rdi
	jle .Lend

	# Save original n in r8
	movq %rdi, %r8

	# Calculate vector count (n / 4)
	movq %rdi, %rax
	shr $2, %rax

	# Load a into ymm0 (broadcast)
	vbroadcastsd %xmm0, %ymm0

	# Vector loop: process 4 doubles at a time
	# rsi = pointer, rax = number of vectors to process
	# If rax == 0, skip vector loop
	cmpq $0, %rax
	je .Lvec_done

.Lvec_loop:
	vmovupd (%rsi), %ymm1
	vmulpd %ymm0, %ymm1, %ymm1
	vmovupd %ymm1, (%rsi)
	addq $32, %rsi
	decq %rax
	jnz .Lvec_loop

.Lvec_done:
	# Scalar tail: process remaining elements (n % 4)
	movq %r8, %rax
	andq $3, %rax

	jz .Lend

.Lscalar_loop:
	vmovsd (%rsi), %xmm1
	vmulsd %xmm0, %xmm1, %xmm1
	vmovsd %xmm1, (%rsi)
	addq $8, %rsi
	decq %rax
	jnz .Lscalar_loop

.Lend:
	vzeroupper
	ret
	.size scal, .-scal
