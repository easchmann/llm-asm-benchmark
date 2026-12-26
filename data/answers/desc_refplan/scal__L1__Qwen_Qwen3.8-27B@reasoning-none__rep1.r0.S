	.text
	.globl scal
	.type scal, @function
scal:
	# rdi = n, rsi = x, xmm0 = a
	# We need to scale x[0..n-1] by a.
	
	# Check if n is zero (though problem says n >= 1, but let's be safe)
	cmpq $0, %rdi
	jle .Lend

	# Save original n
	movq %rdi, %r8

	# Calculate the number of full 256-bit (4 double) vectors
	# rax = n & -4 (i.e., n rounded down to multiple of 4)
	andq $-4, %rdi
	movq %rdi, %rcx  # rcx = end index for vector loop (multiple of 4)

	# Set up pointer for vector loop
	# rsi already points to x
	# We'll use r9 as index or just use rsi directly

	# Load a into ymm0
	vmovsd %xmm0, %xmm1
	vbroadcastsd %xmm1, %ymm0  # ymm0 = {a, a, a, a}

	# Vector loop
	# We process 4 doubles at a time
	# rsi = current pointer
	# We loop while rsi < x + n*8

	# Let's use a simpler loop structure:
	# rax = number of full vectors (n/4)
	movq %r8, %rax
	shr $2, %rax  # rax = n / 4

	vxorpd %ymm1, %ymm1  # ymm1 to zero for now, will be used as temp

.Lvec_loop:
	vmovupd 24(%rsi), %ymm2  # load x[i+3], x[i+2], x[i+1], x[i+0]
	vmulpd %ymm0, %ymm2, %ymm2
	vmovupd %ymm2, 24(%rsi)  # store back
	addq $32, %rsi
	decq %rax
	jnz .Lvec_loop

	# Scalar tail: process remaining elements
	# rsi points to x + (n/4)*4 * 8 = x + (n/4)*32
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
