	.text
	.globl dot
	.type dot, @function

dot:
	# rdi = n, rsi = x, rdx = y
	# Return value in xmm0

	# Handle n == 0 case
	test %rdi, %rdi
	jz .Lreturn_zero

	# Calculate end pointer: end_x = rsi + n * 8
	# We only need one end pointer since x and y advance in lockstep
	mov %rdi, %rax
	shl $3, %rax          # rax = n * 8
	add %rsi, %rax        # rax = end_x
	mov %rax, %r8         # r8 = end pointer for x (and y implicitly)

	# Initialize 4 YMM accumulators to 0
	vxorpd %ymm0, %ymm0, %ymm0
	vxorpd %ymm1, %ymm1, %ymm1
	vxorpd %ymm2, %ymm2, %ymm2
	vxorpd %ymm3, %ymm3, %ymm3

	# Initialize a scalar accumulator for tail elements (to avoid clobbering ymm0)
	vxorpd %xmm8, %xmm8, %xmm8

	# Main loop: process 16 doubles per iteration (4 chunks of 4)
	# We need at least 16 elements remaining: (r8 - rsi) >= 128
.Lmain_loop:
	mov %r8, %rax
	subq $128, %rax
	cmp %rsi, %rax
	jb .Ltail_start

	# Process 4 chunks of 4 elements each
	vmovupd 0(%rsi),  %ymm4
	vmovupd 0(%rdx),  %ymm5
	vmulpd  %ymm5, %ymm4, %ymm4
	vaddpd  %ymm4, %ymm0, %ymm0

	vmovupd 32(%rsi), %ymm4
	vmovupd 32(%rdx), %ymm5
	vmulpd  %ymm5, %ymm4, %ymm4
	vaddpd  %ymm4, %ymm1, %ymm1

	vmovupd 64(%rsi), %ymm4
	vmovupd 64(%rdx), %ymm5
	vmulpd  %ymm5, %ymm4, %ymm4
	vaddpd  %ymm4, %ymm2, %ymm2

	vmovupd 96(%rsi), %ymm4
	vmovupd 96(%rdx), %ymm5
	vmulpd  %ymm5, %ymm4, %ymm4
	vaddpd  %ymm4, %ymm3, %ymm3

	addq $128, %rsi
	addq $128, %rdx
	jmp .Lmain_loop

.Ltail_start:
	# Process remaining elements in chunks of 4, then scalar
	# Check if at least 4 elements remain
.Ltail_vec:
	mov %r8, %rax
	subq $32, %rax
	cmp %rsi, %rax
	jb .Ltail_scalar

	vmovupd (%rsi), %ymm4
	vmovupd (%rdx), %ymm5
	vmulpd  %ymm5, %ymm4, %ymm4
	vaddpd  %ymm4, %ymm0, %ymm0
	addq $32, %rsi
	addq $32, %rdx
	jmp .Ltail_vec

.Ltail_scalar:
	# Process remaining 0-3 elements scalarly
.Ltail_scalar_loop:
	mov %r8, %rax
	cmp %rsi, %rax
	je .Lreduce

	vmovsd (%rsi), %xmm6
	vmovsd (%rdx), %xmm7
	vmulsd %xmm7, %xmm6, %xmm6
	vaddsd %xmm6, %xmm8, %xmm8

	addq $8, %rsi
	addq $8, %rdx
	jmp .Ltail_scalar_loop

.Lreduce:
	# Reduce the 4 YMM accumulators to a single value
	# First, add ymm0 + ymm1 -> ymm0, ymm2 + ymm3 -> ymm2
	vaddpd %ymm1, %ymm0, %ymm0
	vaddpd %ymm3, %ymm2, %ymm2

	# Now ymm0 = [a+e, b+f, c+g, d+h]
	# ymm2 = [i+m, j+n, k+o, l+p]
	# Add ymm2 to ymm0
	vaddpd %ymm2, %ymm0, %ymm0

	# Now ymm0 has 4 partial sums: [s0, s1, s2, s3]
	# We need to sum these 4 values.
	# Extract upper 128 bits to xmm1
	vextractf128 $1, %ymm0, %xmm1
	# Add lower and upper 128-bit halves
	vaddpd %xmm1, %xmm0, %xmm0
	# Now xmm0 = [s0+s2, s1+s3]
	# Sum the two doubles in xmm0
	# Shuffle to get the upper double
	shufpd $3, %xmm0, %xmm1
	# Now xmm1 = [s1+s3, s1+s3]
	# Add the upper double to the lower double
	vaddpd %xmm1, %xmm0, %xmm0
	# Now xmm0 = [s0+s2+s1+s3, s0+s2+s1+s3]
	
	# Add the scalar tail sum (in xmm8) to the vector sum (in xmm0)
	# Since xmm0 contains the sum in both lanes, we just add the lower lane of xmm8
	vaddsd %xmm8, %xmm0, %xmm0

	# Result is in xmm0
	vzeroupper
	ret

.Lreturn_zero:
	vxorpd %xmm0, %xmm0, %xmm0
	vzeroupper
	ret

	.size dot, .-dot
