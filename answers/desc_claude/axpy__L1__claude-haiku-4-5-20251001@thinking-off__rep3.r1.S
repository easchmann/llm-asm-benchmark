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
	
	# Check if we can use AVX2 (process 4 doubles at a time)
	cmp	$4, %rdi
	jl	.axpy_scalar_loop_start
	
	# AVX2 vectorized loop (process 4 doubles per iteration)
	# Broadcast a into a 256-bit register
	vbroadcastsd	%xmm0, %ymm1	# ymm1 = [a, a, a, a]
	
	xor	%rax, %rax			# Counter for vectorized loop (element index)
	mov	%rdi, %rcx
	shr	$2, %rcx			# rcx = n / 4 (number of 4-element blocks)
	
.axpy_avx2_loop:
	test	%rcx, %rcx
	jz	.axpy_scalar_cleanup
	
	# Load 4 elements from x
	vmovupd	(%rsi, %rax, 8), %ymm2	# ymm2 = [x[rax], x[rax+1], x[rax+2], x[rax+3]]
	
	# Load 4 elements from y
	vmovupd	(%rdx, %rax, 8), %ymm3	# ymm3 = [y[rax], y[rax+1], y[rax+2], y[rax+3]]
	
	# Compute a * x[i]
	vmulpd	%ymm1, %ymm2, %ymm2	# ymm2 = [a*x[rax], a*x[rax+1], a*x[rax+2], a*x[rax+3]]
	
	# Add y[i]
	vaddpd	%ymm3, %ymm2, %ymm2	# ymm2 = [a*x[rax]+y[rax], ...]
	
	# Store result back to y
	vmovupd	%ymm2, (%rdx, %rax, 8)
	
	add	$4, %rax
	dec	%rcx
	jmp	.axpy_avx2_loop
	
.axpy_scalar_cleanup:
	# Handle remaining elements (0-3 elements)
	# rax already contains the index of first remaining element
	mov	%rdi, %rcx
	and	$3, %rcx			# rcx = n % 4
	test	%rcx, %rcx
	jz	.axpy_done
	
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
	
.axpy_scalar_loop_start:
	# For n < 4, start scalar loop with rax = 0
	xor	%rax, %rax
	jmp	.axpy_scalar_loop
	
.axpy_done:
	vzeroupper		# Clear upper 128 bits of YMM registers
	ret
	
	.size	axpy, .-axpy
