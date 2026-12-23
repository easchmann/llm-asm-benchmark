	.text
	.globl dot
	.type dot, @function

dot:
	# Arguments:
	#   %rdi = n
	#   %rsi = x
	#   %rdx = y

	# Zero out the upper 128 bits of YMM registers to avoid AVX state penalties
	# and to ensure clean state. We'll use vzeroupper at the end too.
	vzeroall

	# Initialize scalar accumulator to 0.0
	movsd $0.0, %xmm0

	# Initialize vector accumulator to 0.0
	vxorpd %ymm1, %ymm1, %ymm1

	# Calculate n % 4 and n / 4
	# We'll use %rax as a temporary for the original n
	movq %rdi, %rax

	# n % 4
	movq %rax, %rcx
	andq $3, %rcx        # %rcx = n_remain

	# n / 4
	shrq $2, %rax        # %rax = n_vec (number of vector iterations)

	# If n_remain != 0, adjust pointers? No, we process vector part first, then tail.
	# But wait, the vector part processes the first (n - n_remain) elements.
	# So we process %rax iterations of 4 elements.
	# After that, the pointers %rsi and %rdx point to the start of the remaining n_remain elements.
	# This is correct.

	# Vector loop
	cmpq $0, %rax
	je .Ltail           # If no vector part, jump to tail

.Lvec_loop:
	# Load 4 doubles from x and y
	vmovupd (%rsi), %ymm2     # Load x
	vmovupd (%rdx), %ymm3     # Load y

	# Multiply: ymm2 = ymm2 * ymm3
	vmulpd %ymm3, %ymm2, %ymm2

	# Add to accumulator: ymm1 += ymm2
	vaddpd %ymm2, %ymm1, %ymm1

	# Update pointers
	addq $32, %rsi
	addq $32, %rdx

	# Decrement counter
	decq %rax
	jnz .Lvec_loop

	# Reduce the vector accumulator ymm1 to a scalar
	# ymm1 contains [d0, d1, d2, d3]
	# We want d0 + d1 + d2 + d3

	# Move lower 128 bits to xmm0? No, xmm0 has scalar accumulator.
	# Let's use temporary registers for reduction.
	# ymm1 lower: [d0, d1] in xmm1 (lower part of ymm1)
	# ymm1 upper: [d2, d3] in ymm2? No, use vextractf128

	vextractf128 $1, %ymm1, %ymm2   # Upper 128 bits: [d2, d3] in ymm2 (and xmm2)
	# Now xmm1 has [d0, d1] (lower part of ymm1)
	# Add [d0, d1] + [d2, d3] -> [d0+d2, d1+d3] in xmm1
	vaddpd %xmm2, %xmm1, %xmm1

	# Now xmm1 has [sum_low, sum_high] = [d0+d2, d1+d3]
	# We need sum_low + sum_high
	# Use movlhps to swap: xmm2 = [sum_high, sum_high]?
	# movlhps: high 64 bits of source to low 64 bits of destination
	# We want to add the two halves.
	# haddpd is in SSE3, but let's stick to simple ops if possible.
	# Or:
	movlhps %xmm1, %xmm2   # xmm2 = [sum_high, sum_high] (high part copied to low)
	addsd %xmm2, %xmm1     # xmm1 = (d0+d2) + (d1+d3) = total vector sum

	# Add vector sum to scalar accumulator
	addsd %xmm1, %xmm0

.Ltail:
	# Process remaining elements in %rcx (0 to 3)
	# %rsi points to x[n - n_remain]
	# %rdx points to y[n - n_remain]

	cmpq $0, %rcx
	je .Lend             # If no tail, we're done

.Ltail_loop:
	# Load x[i] and y[i]
	movsd (%rsi), %xmm2
	movsd (%rdx), %xmm3

	# Multiply
	mulsd %xmm3, %xmm2

	# Add to accumulator
	addsd %xmm2, %xmm0

	# Update pointers
	addq $8, %rsi
	addq $8, %rdx

	# Decrement
	decq %rcx
	jnz .Ltail_loop

.Lend:
	# Clear upper YMM bits to avoid state penalty
	vzeroupper

	# Return value in %xmm0
	ret

	.size dot, .-dot
