.globl axpy
axpy:
	# Arguments:
	# rdi = n (number of elements)
	# xmm0 = a (scalar double)
	# rsi = x (pointer to input array)
	# rdx = y (pointer to output array)
	
	# Broadcast 'a' to all 4 lanes of ymm0
	vbroadcastsd xmm0, ymm0
	
	# Calculate number of elements that can be processed by AVX2 (multiple of 4)
	mov rax, rdi
	and rax, -4		# rax = 4 * floor(n/4)
	
	# Check if there are any complete 4-element chunks
	test rax, rax
	jz scalar_loop_init
	
	# Process 4 elements at a time using AVX2
	xor rcx, rcx		# rcx = element counter
	
avx2_loop:
	vmovupd ymm1, [rsi + rcx * 8]
	vmovupd ymm2, [rdx + rcx * 8]
	vmulpd ymm1, ymm0, ymm1
	vaddpd ymm1, ymm2, ymm1
	vmovupd [rdx + rcx * 8], ymm1
	
	add rcx, 4
	cmp rcx, rax
	jl avx2_loop
	
	# Clear upper 128 bits of YMM registers
	vzeroupper

scalar_loop_init:
	# Initialize rcx if we skipped AVX2 loop, otherwise keep it from the loop
	cmp rdi, 4
	jge scalar_loop
	xor rcx, rcx

scalar_loop:
	cmp rcx, rdi
	jge done
	
	movsd xmm1, [rsi + rcx * 8]
	mulsd xmm1, xmm0
	movsd xmm2, [rdx + rcx * 8]
	addsd xmm1, xmm2
	movsd [rdx + rcx * 8], xmm1
	
	inc rcx
	jmp scalar_loop

done:
	ret
