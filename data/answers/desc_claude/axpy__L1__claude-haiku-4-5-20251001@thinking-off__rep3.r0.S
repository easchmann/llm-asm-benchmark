	.text
	.globl	axpy
	.type	axpy, @function

axpy:
	# Arguments (System V x86-64 calling convention):
	# rdi = n (number of elements)
	# xmm0 = a (scalar double)
	# rsi = x (pointer to array)
	# rdx = y (pointer to array)
	
	# Check if n <= 0
	test	%rdi, %rdi
	jle	.axpy_done
	
	# Broadcast scalar a into xmm1 for AVX2 operations
	# xmm0 already contains a
	
	# Check if we can use AVX2 (process 4 doubles at a time)
	cmp	$4, %rdi
	jl	.axpy_scalar_loop
	
	# AVX2 vectorized loop (process 4 doubles per iteration)
	# We need to broadcast a into a 256-bit register
	vbroadcastsd	%xmm0, %ymm1	# ymm1 = [a, a, a, a]
	
	xor	%rax, %rax			# Counter for vectorized loop
	mov	%rdi, %rcx
	shr	$2, %rcx			# rcx = n / 4 (number of 4-element blocks)
	
.axpy_avx2_loop:
	cmp	%rax, %rcx
	jle	.axpy_scalar_cleanup
	
	# Load 4 elements from x
	vmovupd	(%rsi, %rax, 8), %ymm2	# ymm2 = [x[4*rax], x[4*rax+1], x[4*rax+2], x[4*rax+3]]
	
	# Load 4 elements from y
	vmovupd	(%rdx, %rax, 8), %ymm3	# ymm3 = [y[4*rax], y[4*rax+1], y[4*rax+2], y[4*rax+3]]
	
	# Compute a * x[i]
	vmulpd	%ymm1, %ymm2, %ymm2	# ymm2 = [a*x[4*rax], a*x[4*rax+1], a*x[4*rax+2], a*x[4*rax+3]]
	
	# Add y[i]
	vaddpd	%ymm3, %ymm2, %ymm2	# ymm2 = [a*x[4*rax]+y[4*rax], ...]
	
	# Store result back to y
	vmovupd	%ymm2, (%rdx, %rax, 8)
	
	add	$4, %rax
	jmp	.axpy_avx2_loop
	
.axpy_scalar_cleanup:
	# Handle remaining elements (0-3 elements)
	mov	%rdi, %rcx
	and	$3, %rcx			# rcx = n % 4
	test	%rcx, %rcx
	jz	.axpy_done
	
	# Compute starting index for remaining elements
	mov	%rdi, %rax
	and	$-4, %rax			# rax = (n / 4) * 4
	
.axpy_scalar_loop:
	cmp	%rax, %rdi
	jle	.axpy_done
	
	# Load x[rax]
	movsd	(%rsi, %rax, 8), %xmm2
	
	# Load y[rax]
	movsd	(%rdx, %rax, 8), %xmm3
	
	# Compute a * x[rax]
	mulsd	%xmm0, %xmm2
	
	# Add y[rax]
	addsd	%xmm3, %xmm2
	
	# Store result back to y[rax]
	movsd	%xmm2, (%rdx, %rax, 8)
	
	add	$1, %rax
	jmp	.axpy_scalar_loop
	
.axpy_done:
	vzeroupper		# Clear upper 128 bits of YMM registers
	ret
	
	.size	axpy, .-axpy
