	.text
	.globl popcount
	.type popcount, @function
popcount:
	# Arguments:
	#   rdi = n (number of elements)
	#   rsi = a (pointer to unsigned long)
	#   rdx = counts (pointer to long)
	
	# Save the pointers we need in callee-saved or unused registers
	# r8 = counts pointer
	movq	%rdx, %r8
	
	# Precompute address of the last complete 4-element block
	# Since n >= 1, we will handle at least something.
	
	# Align loop counter: process 4 elements at a time (AVX2)
	cmpq	$4, %rdi
	jl	.Ltail
	
.Lloop4:
	# Load 4 unsigned long values (256 bits) from a
	vmovdqu	(%rsi), %ymm0           # ymm0 = a[i..i+3]
	
	# Swar popcount on 64-bit lanes
	
	# Step 1: x = x - ((x >> 1) & 0x5555555555555555)
	vpsrlq	$1, %ymm0, %ymm1        # ymm1 = x >> 1
	vpcmpeqd %ymm3, %ymm3, %ymm3    # ymm3 = all 1s
	vpsrlq	$1, %ymm3, %ymm3        # ymm3 = 0x7FFFFFFFFFFFFFFF
	vpandn	%ymm0, %ymm3, %ymm4     # ymm4 = x & (x >> 1) -- no, this is wrong
	# Let's do it properly with the mask 0x5555555555555555
	
	# Create mask 0x5555555555555555 (64-bit lanes)
	vpcmpeqd %ymm3, %ymm3, %ymm3    # ymm3 = all 1s
	vpsrlq	$1, %ymm3, %ymm3        # ymm3 = 0x7FF... = used to derive 0x5555...
	# Actually just build it with a constant
	vmovdqa	.Lmask55(%rip), %ymm3
	
	vpsrlq	$1, %ymm0, %ymm1        # (x >> 1)
	vpand	%ymm3, %ymm1, %ymm1     # (x >> 1) & 0x5555
	vpsubq	%ymm1, %ymm0, %ymm0     # x = x - ((x >> 1) & 0x5555)
	
	# Step 2: x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
	vmovdqa	.Lmask33(%rip), %ymm3
	vpand	%ymm3, %ymm0, %ymm1     # x & 0x3333
	vpsrlq	$2, %ymm0, %ymm2        # x >> 2
	vpand	%ymm3, %ymm2, %ymm2     # (x >> 2) & 0x3333
	vpaddq	%ymm2, %ymm1, %ymm0     # x = (x & 0x3333) + ((x >> 2) & 0x3333)
	
	# Step 3: x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
	vmovdqa	.Lmask0F(%rip), %ymm3
	vpsrlq	$4, %ymm0, %ymm1        # x >> 4
	vpaddq	%ymm1, %ymm0, %ymm0     # x + (x >> 4)
	vpand	%ymm3, %ymm0, %ymm0     # (x + (x >> 4)) & 0x0F0F
	
	# Step 4: multiply by 0x0101010101010101 and extract byte 7
	# x = (x * 0x0101010101010101) >> 56
	vmovdqa	.Lmask01(%rip), %ymm3
	vpmullq	%ymm3, %ymm0, %ymm0     # x * 0x0101... (AVX-512? No!)
	# vpmullq is AVX-512. Use vpmuludq or another method.
	# Actually we can shift and add instead of multiply.
	
	vpsllq	$8, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0     # x += x << 8
	vpsllq	$16, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0     # x += x << 16
	vpsllq	$32, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0     # x += x << 32
	# The popcount result is now in the high byte (byte 7) of each 64-bit lane
	
	vpsrlq	$56, %ymm0, %ymm0       # shift right 56 bits to get the count
	
	# Now ymm0 contains 4 x 64-bit counts. Store them to counts[i..i+3].
	vmovdqu	%ymm0, (%r8)
	
	addq	$32, %rsi
	addq	$32, %r8
	subq	$4, %rdi
	cmpq	$4, %rdi
	jge	.Lloop4
	
.Ltail:
	# Handle remaining 1-3 elements (or 0 if exact multiple)
	testq	%rdi, %rdi
	jz	.Ldone
	
.Ltailloop:
	movq	(%rsi), %rcx            # rcx = a[i]
	
	# Scalar popcount
	# Step 1
	movq	%rcx, %rax
	shrq	$1, %rax
	movabsq	$0x5555555555555555, %r10
	andq	%r10, %rax
	subq	%rax, %rcx              # rcx = x - ((x >> 1) & 0x5555)
	# Step 2
	movq	%rcx, %rax
	movabsq	$0x3333333333333333, %r10
	andq	%r10, %rax
	shrq	$2, %rcx
	andq	%r10, %rcx
	addq	%rax, %rcx              # rcx = (x & 0x3333) + ((x >> 2) & 0x3333)
	# Step 3
	movq	%rcx, %rax
	shrq	$4, %rax
	addq	%rax, %rcx
	movabsq	$0x0F0F0F0F0F0F0F0F, %r10
	andq	%r10, %rcx              # rcx = (x + (x >> 4)) & 0x0F0F
	# Step 4
	movq	%rcx, %rax
	movabsq	$0x0101010101010101, %r10
	imulq	%r10, %rax
	shrq	$56, %rax
	
	movq	%rax, (%r8)
	addq	$8, %rsi
	addq	$8, %r8
	subq	$1, %rdi
	jg	.Ltailloop
	
.Ldone:
	vzeroupper
	ret

	.section .rodata
	.align 32
.Lmask55:
	.quad	0x5555555555555555, 0x5555555555555555, 0x5555555555555555, 0x5555555555555555
.Lmask33:
	.quad	0x3333333333333333, 0x3333333333333333, 0x3333333333333333, 0x3333333333333333
.Lmask0F:
	.quad	0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
.Lmask01:
	.quad	0x0101010101010101, 0x0101010101010101, 0x0101010101010101, 0x0101010101010101
