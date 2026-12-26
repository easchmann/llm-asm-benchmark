.globl scal
scal:
	# rdi = n (number of elements)
	# xmm0 = a (scalar multiplier)
	# rsi = x (pointer to array of doubles)
	
	# Broadcast scalar 'a' to all 4 lanes of ymm0
	vbroadcastsd %xmm0, %ymm0
	
	# Initialize element counter to 0
	xor %rcx, %rcx
	
	# Calculate n - 4 for loop comparison
	mov %rdi, %rax
	sub $4, %rax
	
	# Process 4 elements at a time
.loop4:
	cmp %rax, %rcx
	jg .remainder
	
	# Load 4 doubles from x[rcx:rcx+4]
	vmovupd (%rsi, %rcx, 8), %ymm1
	
	# Multiply packed doubles by scalar
	vmulpd %ymm0, %ymm1, %ymm1
	
	# Store back to x[rcx:rcx+4]
	vmovupd %ymm1, (%rsi, %rcx, 8)
	
	# Process next 4 elements
	add $4, %rcx
	jmp .loop4
	
	# Process remaining elements (0-3)
.remainder:
	cmp %rcx, %rdi
	jle .done
	
	# Load one double from x[rcx]
	movsd (%rsi, %rcx, 8), %xmm1
	
	# Multiply by scalar
	mulsd %xmm0, %xmm1
	
	# Store back to x[rcx]
	movsd %xmm1, (%rsi, %rcx, 8)
	
	# Process next element
	add $1, %rcx
	jmp .remainder
	
.done:
	ret
