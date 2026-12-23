.globl axpy

.section .text
axpy:
	# rdi = n (number of elements)
	# xmm0 = a (scalar multiplier)
	# rsi = x (pointer to x array)
	# rdx = y (pointer to y array)
	
	# Handle edge case where n <= 0
	cmp $0, %rdi
	jle .L_done
	
	# Check if we can use AVX2 (process 4 doubles at a time)
	cmp $4, %rdi
	jl .L_scalar_loop
	
	# Broadcast scalar a into ymm0
	vbroadcastsd %xmm0, %ymm0
	
	# Calculate number of 4-element chunks
	mov %rdi, %rax
	shr $2, %rax          # rax = n / 4
	
	xor %rcx, %rcx        # rcx = chunk counter
	
.L_avx2_loop:
	cmp %rax, %rcx
	jge .L_scalar_remainder
	
	# Calculate byte offset: rcx * 4 * 8 = rcx * 32
	mov %rcx, %r8
	shl $5, %r8           # r8 = rcx * 32 (byte offset)
	
	# Load 4 elements from x
	vmovupd (%rsi, %r8), %ymm1
	
	# Load 4 elements from y
	vmovupd (%rdx, %r8), %ymm2
	
	# Compute: ymm2 = a * ymm1 + ymm2
	vfmadd231pd %ymm1, %ymm0, %ymm2
	
	# Store result back to y
	vmovupd %ymm2, (%rdx, %r8)
	
	add $1, %rcx
	jmp .L_avx2_loop
	
.L_scalar_remainder:
	# rcx now contains the number of chunks processed
	# Convert chunk count to element count
	shl $2, %rcx          # rcx = rcx * 4 (number of elements processed)
	
	vzeroupper
	
.L_scalar_loop:
	cmp %rcx, %rdi
	jle .L_done
	
	# Load one double from x
	movsd (%rsi, %rcx, 8), %xmm1
	
	# Load one double from y
	movsd (%rdx, %rcx, 8), %xmm2
	
	# Compute: xmm2 = a * xmm1 + xmm2
	mulsd %xmm0, %xmm1
	addsd %xmm2, %xmm1
	
	# Store result back to y
	movsd %xmm1, (%rdx, %rcx, 8)
	
	inc %rcx
	jmp .L_scalar_loop
	
.L_done:
	ret
