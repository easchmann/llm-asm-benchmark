	.text
	.globl scal
	.type scal, @function
scal:
	# rdi = n, rsi = x, xmm0 = a

	# Check if n is zero (though problem says n >= 1, but let's be safe)
	cmpq $0, %rdi
	jle .Lend

	# Save original n in r8
	movq %rdi, %r8

	# Calculate the number of full 256-bit (4 double) vectors
	# rax = n rounded down to multiple of 4
	andq $-4, %rdi
	movq %rdi, %rcx  # rcx = end index for vector loop (multiple of 4)

	# Load a into ymm0 (broadcast)
	vbroadcastsd %xmm0, %ymm0  # ymm0 = {a, a, a, a}

	# Vector loop
	# rsi = current pointer, we'll use rax as counter (number of vectors)
	movq %r8, %rax
	shr $2, %rax  # rax = n / 4

.Lvec_loop:
	vmovupd (%rsi), %ymm1
	vmulpd %ymm0, %ymm1, %ymm1
	vmovupd %ymm1, (%rsi)
	addq $32, %rsi
	decq %rax
	jnz .Lvec_loop

	# Scalar tail: process remaining elements
	# rsi points to x + (n/4)*32
	# Number of remaining elements = n % 4
	movq %r8, %rax
	andq $3, %rax  # rax = n % 4

	jz .Lend  # if no remaining, skip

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
