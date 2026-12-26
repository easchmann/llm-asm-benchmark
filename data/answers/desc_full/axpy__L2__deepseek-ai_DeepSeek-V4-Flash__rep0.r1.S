	.globl axpy
	.text
axpy:
	# System V AMD64: rdi=n, xmm0=a, rsi=x, rdx=y
	# n (rdi) is at least 1.
	
	# Save non-volatile registers we use
	push %rbx
	push %r12
	push %r13
	push %r14
	
	# We'll use r8 = n, r9 = x, r10 = y for pointer arithmetic
	mov %rdi, %r8
	mov %rsi, %r9
	mov %rdx, %r10
	
	# Broadcast scalar a into ymm0 (AVX)
	vbroadcastsd %xmm0, %ymm0
	
	# 8 elements per AVX loop iteration (256 bits)
	mov %r8, %r11
	shr $3, %r11          # r11 = n / 8
	test %r11, %r11
	je .Lremainder8       # if n < 8, skip AVX loop
	
	.align 16
.Lloop8:
	# Load 4 doubles from x and y
	vmovupd (%r9), %ymm1
	vmovupd (%r10), %ymm2
	
	# y = a*x + y
	vfmadd231pd %ymm1, %ymm0, %ymm2
	
	# Store back
	vmovupd %ymm2, (%r10)
	
	# Advance pointers
	add $32, %r9
	add $32, %r10
	dec %r11
	jne .Lloop8
	
	# Calculate remainder (0..7)
	mov %r8, %r11
	and $7, %r11
	je .Ldone            # exact multiple of 8
	
.Lremainder8:
	# Process remaining elements (1..7)
	# Use scalar/SSE2 for simplicity and correctness
	
	# Process 4 elements if possible
	cmp $4, %r11
	jl .Lless4
	
	# At least 4 remain: use 128-bit AVX
	vmovupd (%r9), %xmm1
	vmovupd (%r10), %xmm2
	vfmadd231pd %xmm1, %xmm0, %xmm2   # xmm0 has broadcast in low 128 bits
	vmovupd %xmm2, (%r10)
	add $32, %r9
	add $32, %r10
	sub $4, %r11
	
.Lless4:
	# Now r11 is 0..3
	cmp $2, %r11
	jl .Lone
	
	# Process 2 elements
	movsd (%r9), %xmm1
	movhpd 8(%r9), %xmm1
	movsd (%r10), %xmm2
	movhpd 8(%r10), %xmm2
	mulpd %xmm0, %xmm1   # xmm0 has a in both lanes
	addpd %xmm1, %xmm2
	movsd %xmm2, (%r10)
	movhpd %xmm2, 8(%r10)
	add $16, %r9
	add $16, %r10
	sub $2, %r11
	
.Lone:
	# Process remaining 0 or 1 element
	cmp $1, %r11
	jl .Ldone
	
	# One element
	movsd (%r9), %xmm1
	movsd (%r10), %xmm2
	mulsd %xmm0, %xmm1
	addsd %xmm1, %xmm2
	movsd %xmm2, (%r10)
	
.Ldone:
	# Restore registers
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret
