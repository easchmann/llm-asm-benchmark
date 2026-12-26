	.globl axpy
	.text
axpy:
	# System V AMD64: rdi=n, xmm0=a, rsi=x, rdx=y
	# n (rdi) is at least 1.
	
	# Save non-volatile registers
	push %rbx
	push %r12
	push %r13
	push %r14
	
	# Setup
	mov %rdi, %r8          # r8 = n
	mov %rsi, %r9          # r9 = x
	mov %rdx, %r10         # r10 = y
	
	# Broadcast scalar a into ymm0 (all 4 doubles)
	vbroadcastsd %xmm0, %ymm0
	
	# Process 8 elements at a time using AVX
	mov %r8, %r11
	shr $3, %r11           # r11 = n/8
	test %r11, %r11
	je .Lremainder8
	
	.align 16
.Lloop8:
	vmovupd (%r9), %ymm1
	vmovupd (%r10), %ymm2
	vmulpd %ymm0, %ymm1, %ymm1
	vaddpd %ymm1, %ymm2, %ymm2
	vmovupd %ymm2, (%r10)
	
	add $32, %r9
	add $32, %r10
	dec %r11
	jne .Lloop8
	
	# Compute remainder
	mov %r8, %r11
	and $7, %r11
	je .Ldone
	
.Lremainder8:
	# Process 4 elements if possible
	cmp $4, %r11
	jl .Lless4
	
	vmovupd (%r9), %xmm1
	vmovupd (%r10), %xmm2
	# Extract broadcast a from ymm0's low 128 bits
	vmovapd %ymm0, %ymm3
	vextractf128 $0, %ymm3, %xmm3  # xmm3 has a in both 64-bit lanes
	vmulpd %xmm3, %xmm1, %xmm1
	vaddpd %xmm1, %xmm2, %xmm2
	vmovupd %xmm2, (%r10)
	
	add $32, %r9
	add $32, %r10
	sub $4, %r11
	
.Lless4:
	# Process 2 elements if possible
	cmp $2, %r11
	jl .Lone
	
	# Load 2 doubles from x
	movsd (%r9), %xmm1
	movhpd 8(%r9), %xmm1
	# Load 2 doubles from y
	movsd (%r10), %xmm2
	movhpd 8(%r10), %xmm2
	# Get broadcast a in xmm3
	vmovapd %ymm0, %ymm3
	vextractf128 $0, %ymm3, %xmm3
	vmulpd %xmm3, %xmm1, %xmm1
	vaddpd %xmm1, %xmm2, %xmm2
	movsd %xmm2, (%r10)
	movhpd %xmm2, 8(%r10)
	
	add $16, %r9
	add $16, %r10
	sub $2, %r11
	
.Lone:
	# Process remaining 0 or 1 element
	cmp $1, %r11
	jl .Ldone
	
	movsd (%r9), %xmm1
	movsd (%r10), %xmm2
	# Get scalar a from xmm0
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
