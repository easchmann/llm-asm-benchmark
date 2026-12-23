.globl dot
dot:
	# rdi = n (number of elements)
	# rsi = x pointer
	# rdx = y pointer
	# Return value in xmm0
	
	# Initialize sum to zero
	vxorpd %ymm0, %ymm0, %ymm0
	
	# Check if n <= 0 (guaranteed n >= 1, but handle anyway)
	cmp $0, %rdi
	jle .done
	
	# Calculate number of 4-double blocks
	mov %rdi, %rax
	shr $2, %rax                # rax = n / 4
	
	cmp $0, %rax
	je .handle_remainder
	
	# Loop through 4-double blocks with AVX2
	xor %rcx, %rcx              # rcx = block counter
	
.loop_avx2:
	# Load 4 doubles from x and y
	vmovupd (%rsi,%rcx,8), %ymm1
	vmovupd (%rdx,%rcx,8), %ymm2
	
	# Multiply and accumulate
	vmulpd %ymm2, %ymm1, %ymm1
	vaddpd %ymm1, %ymm0, %ymm0
	
	# Next block
	add $4, %rcx
	cmp %rax, %rcx
	jl .loop_avx2
	
.handle_remainder:
	# Reduce ymm0 to xmm0 by summing high and low 128-bit parts
	vextractf128 $1, %ymm0, %xmm1  # xmm1 = high 128 bits of ymm0
	addpd %xmm1, %xmm0             # xmm0 += xmm1 (now has 2 partial sums)
	
	# Reduce xmm0 to scalar by adding its two doubles
	movapd %xmm0, %xmm1
	psrldq $8, %xmm1               # Shift right by 8 bytes to get high double
	addsd %xmm1, %xmm0
	
	# Handle remaining elements (0-3)
	mov %rdi, %rcx
	and $3, %rcx                # rcx = n % 4
	
	cmp $0, %rcx
	je .done
	
	# Starting index for remaining elements
	mov %rdi, %rax
	sub %rcx, %rax              # rax = n - (n % 4)
	
.loop_scalar:
	movsd (%rsi,%rax,8), %xmm1
	movsd (%rdx,%rax,8), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	
	add $1, %rax
	cmp %rdi, %rax
	jl .loop_scalar
	
.done:
	ret
