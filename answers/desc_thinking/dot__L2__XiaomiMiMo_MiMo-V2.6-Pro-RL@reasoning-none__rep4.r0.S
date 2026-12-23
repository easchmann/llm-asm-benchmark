	.text
	.globl dot
	.type dot, @function
dot:
	# System V AMD64 ABI: rdi = n, rsi = x, rdx = y
	# Calculate loop count for 4 elements per iteration
	movq	%rdi, %rcx
	shrq	$2, %rcx		# rcx = n / 4
	# If rcx is zero, skip the vectorized loop
	jz	4f

	vzeroupper
	vpxor	%xmm0, %xmm0, %xmm0	# Partial sum accumulator for ymm0

	vec_loop:
	# Load 4 doubles from x and y
	vmovupd	(%rsi), %ymm1
	vmovupd	(%rdx), %ymm2
	
	# Multiply and add to accumulator
	vfmadd231pd %ymm1, %ymm2, %ymm0

	addq	$32, %rsi		# Advance x pointer by 32 bytes
	addq	$32, %rdx		# Advance y pointer by 32 bytes
	decq	%rcx
	jnz	vec_loop

	# Horizontal sum of ymm0 into xmm0
	vextracti128 $1, %ymm0, %xmm1	# Extract upper 128 bits
	vaddpd	%xmm0, %xmm1, %xmm0	# Add upper and lower
	vunpckhpd %xmm0, %xmm0, %xmm1	# Extract high double
	vaddsd	%xmm0, %xmm1, %xmm0	# Add to get sum of 4

4:
	# Process remaining elements (n % 4)
	movq	%rdi, %rcx
	andq	$3, %rcx		# rcx = n % 4
	jz	done		# If zero remainder, we are done

	rem_loop:
	vmovsd	(%rsi), %xmm1
	vmovsd	(%rdx), %xmm2
	vfmadd231sd %xmm1, %xmm2, %xmm0
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	rem_loop

done:
	ret
	.size dot, .-dot
