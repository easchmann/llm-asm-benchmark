	.text
	.globl dot
	.type dot, @function

dot:
	# System V ABI for x86-64 Linux:
	# %rdi = n
	# %rsi = x
	# %rdx = y
	# Return value in %xmm0

	# Initialize vector accumulator to zero
	vxorps %ymm0, %ymm0, %ymm0

	# Move n to %rax
	movq  %rdi, %rax

	# Check if we have at least 4 elements for vector loop
	cmpq  $4, %rax
	jb    .Ltail

.Lvector_loop:
	# Load 4 doubles from x into %ymm1
	vmovups (%rsi), %ymm1
	# Load 4 doubles from y into %ymm2
	vmovups (%rdx), %ymm2
	# Multiply %ymm1 *= %ymm2
	vmulpd %ymm2, %ymm1, %ymm1
	# Add to accumulator %ymm0
	vaddpd %ymm1, %ymm0, %ymm0
	# Advance pointers
	addq  $32, %rsi
	addq  $32, %rdx
	# Decrement count by 4
	subq  $4, %rax
	# Check if we have more
	cmpq  $4, %rax
	jge   .Lvector_loop

.Ltail:
	# Initialize scalar tail accumulator
	vxorps %xmm1, %xmm1, %xmm1

.Ltail_loop:
	cmpq  $0, %rax
	je    .Lcombine
	# Load scalar from x and y
	movsd (%rsi), %xmm2
	movsd (%rdx), %xmm3
	vmulsd %xmm3, %xmm2, %xmm2
	vaddsd %xmm2, %xmm1, %xmm1
	# Advance pointers
	addq  $8, %rsi
	addq  $8, %rdx
	# Decrement count
	decq  %rax
	jmp   .Ltail_loop

.Lcombine:
	# %ymm0 has 4 partial sums
	# %xmm1 has scalar tail sum
	# Extract low and high 128 bits of %ymm0
	vextractf128 $0, %ymm0, %xmm2
	vextractf128 $1, %ymm0, %xmm3
	# Add them: %xmm2 += %xmm3
	vaddpd %xmm3, %xmm2, %xmm2
	# Now %xmm2 has [sum_low_pair, sum_high_pair]
	# Swap the two doubles in %xmm2
	vpermilpd $0x01, %xmm2, %xmm3
	# Add low element of %xmm2 with low element of %xmm3
	vaddsd %xmm3, %xmm2, %xmm2
	# Add tail sum
	vaddsd %xmm1, %xmm2, %xmm2
	# Move result to %xmm0 for return
	movsd %xmm2, %xmm0

	ret
	.size dot, .-dot
