.globl axpy
axpy:
	# Arguments (System V AMD64 ABI):
	# rdi = n (number of elements)
	# xmm0 = a (scalar double)
	# rsi = x (pointer to input array)
	# rdx = y (pointer to output array)
	
	# Broadcast 'a' to all 4 lanes of ymm0
	vbroadcastsd %xmm0, %ymm0
	
	# Calculate number of elements that can be processed by AVX2 (multiple of 4)
	movq %rdi, %rax
	andq $-4, %rax		# rax = 4 * floor(n/4)
	
	# Check if there are any complete 4-element chunks
	testq %rax, %rax
	jz scalar_loop_init
	
	# Process 4 elements at a time using AVX2
	xorq %rcx, %rcx		# rcx = element counter
	
avx2_loop:
	vmovupd (%rsi, %rcx, 8), %ymm1
	vmovupd (%rdx, %rcx, 8), %ymm2
	vmulpd %ymm0, %ymm1, %ymm1
	vaddpd %ymm2, %ymm1, %ymm1
	vmovupd %ymm1, (%rdx, %rcx, 8)
	
	addq $4, %rcx
	cmpq %rax, %rcx
	jl avx2_loop
	
	# Clear upper 128 bits of YMM registers
	vzeroupper

scalar_loop_init:
	# Initialize rcx if we skipped AVX2 loop, otherwise keep it from the loop
	cmpq $4, %rdi
	jge scalar_loop
	xorq %rcx, %rcx

scalar_loop:
	cmpq %rdi, %rcx
	jge done
	
	movsd (%rsi, %rcx, 8), %xmm1
	mulsd %xmm0, %xmm1
	movsd (%rdx, %rcx, 8), %xmm2
	addsd %xmm2, %xmm1
	movsd %xmm1, (%rdx, %rcx, 8)
	
	incq %rcx
	jmp scalar_loop

done:
	ret
