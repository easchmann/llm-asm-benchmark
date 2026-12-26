	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# Arguments:
	# %rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# %rdx = A
	# %rcx = B
	# %r8   = tmp (unused)
	# %r9   = x
	# 8(%rsp) = y

	# Save callee-saved registers
	pushq  %rbx
	pushq  %rbp
	pushq  %r12
	pushq  %r13
	pushq  %r14
	pushq  %r15

	# Save alpha and beta to xmm0 and xmm1 (they are already there, but let's be explicit)
	# Actually, we need to preserve them or reload. Let's move them to memory or keep in xmm0/xmm1.
	# We will use xmm0 for alpha and xmm1 for beta throughout.
	
	# Store alpha and beta in xmm0 and xmm1
	# They are already in xmm0 and xmm1.

	# Setup pointers
	movq   %rdi, %r12          # r12 = n
	movq   %rdx, %r13          # r13 = A
	movq   %rcx, %r14          # r14 = B
	movq   %r9,  %r15          # r15 = x
	movq   8(%rsp), %r10       # r10 = y

	# Loop counter
	xorq   %rbx, %rbx          # rbx = i = 0

.Louter_loop:
	# Check if i < n
	cmpq   %r12, %rbx
	je     .Lend

	# Initialize accumulators for A and B
	vzeroupper
	vxorpd %ymm4, %ymm4, %ymm4
	vxorpd %ymm5, %ymm5, %ymm5
	vxorpd %ymm6, %ymm6, %ymm6
	vxorpd %ymm7, %ymm7, %ymm7
	vxorpd %ymm8, %ymm8, %ymm8
	vxorpd %ymm9, %ymm9, %ymm9
	vxorpd %ymm10, %ymm10, %ymm10
	vxorpd %ymm11, %ymm11, %ymm11

	# Pointers for inner loop
	movq   %r13, %rax          # rax = current A row pointer
	movq   %r14, %rsi          # rsi = current B row pointer
	movq   %r15, %rdx          # rdx = current x pointer

	# Compute number of 16-element blocks
	movq   %r12, %rcx
	shr    $4, %rcx            # rcx = n / 16

.Linner_loop:
	jmp    .Linner_loop_start
.Linner_loop_body:
	# Load 4 YMM words from A
	vmovupd %ymmword 0(%rax), %ymm0
	vmovupd %ymmword 32(%rax), %ymm1
	vmovupd %ymmword 64(%rax), %ymm2
	vmovupd %ymmword 96(%rax), %ymm3

	# Load 4 YMM words from B
	vmovupd %ymmword 0(%rsi), %ymm12
	vmovupd %ymmword 32(%rsi), %ymm13
	vmovupd %ymmword 64(%rsi), %ymm14
	vmovupd %ymmword 96(%rsi), %ymm15

	# Load 4 YMM words from X
	vmovupd %ymmword 0(%rdx), %ymm4
	vmovupd %ymmword 32(%rdx), %ymm5
	vmovupd %ymmword 64(%rdx), %ymm6
	vmovupd %ymmword 96(%rdx), %ymm7

	# FMA for A
	vfmadd213pd %ymm0, %ymm4, %ymm8   # ymm8 += ymm0 * ymm4
	vfmadd213pd %ymm1, %ymm5, %ymm9   # ymm9 += ymm1 * ymm5
	vfmadd213pd %ymm2, %ymm6, %ymm10  # ymm10 += ymm2 * ymm6
	vfmadd213pd %ymm3, %ymm7, %ymm11  # ymm11 += ymm3 * ymm7

	# FMA for B
	# Wait, I need to accumulate A and B separately.
	# Let's use ymm0-3 for A accumulators and ymm4-7 for B accumulators?
	# No, I just used ymm4-7 for X loads.
	# Let's re-assign:
	# ymm0, ymm1, ymm2, ymm3: A accumulators
	# ymm4, ymm5, ymm6, ymm7: B accumulators
	# ymm8-11: A loads
	# ymm12-15: X loads? No, X is loaded into ymm8-11?
	
	# Let's restart the register allocation for the inner loop to avoid confusion.
	# A accumulators: ymm0, ymm1, ymm2, ymm3
	# B accumulators: ymm4, ymm5, ymm6, ymm7
	# A loads: ymm8, ymm9, ymm10, ymm11
	# B loads: ymm12, ymm13, ymm14, ymm15
	# X loads: We can reuse A or B load registers after FMA, but we need X for both A and B FMAs.
	# So we need 4 separate X registers or reload X from memory for B.
	# Since X is the same, we can load X into 4 registers, use them for A, then reuse for B?
	# No, we need them simultaneously if we want to avoid reloading.
	# But we only have 16 YMM registers.
	# 4 for A acc, 4 for B acc, 4 for A load, 4 for B load = 16. No room for X.
	# So we must reload X from memory for the B FMA.
	
	# Corrected Inner Loop:
.Linner_loop_start:
	# Check if rcx > 0
	cmpq   $0, %rcx
	je     .Linner_loop_end

	# Load A
	vmovupd %ymmword 0(%rax), %ymm8
	vmovupd %ymmword 32(%rax), %ymm9
	vmovupd %ymmword 64(%rax), %ymm10
	vmovupd %ymmword 96(%rax), %ymm11

	# Load X
	vmovupd %ymmword 0(%rdx), %ymm12
	vmovupd %ymmword 32(%rdx), %ymm13
	vmovupd %ymmword 64(%rdx), %ymm14
	vmovupd %ymmword 96(%rdx), %ymm15

	# FMA A
	vfmadd213pd %ymm8, %ymm12, %ymm0   # ymm0 += ymm8 * ymm12
	vfmadd213pd %ymm9, %ymm13, %ymm1   # ymm1 += ymm9 * ymm13
	vfmadd213pd %ymm10, %ymm14, %ymm2  # ymm2 += ymm10 * ymm14
	vfmadd213pd %ymm11, %ymm15, %ymm3  # ymm3 += ymm11 * ymm15

	# Load B
	vmovupd %ymmword 0(%rsi), %ymm8
	vmovupd %ymmword 32(%rsi), %ymm9
	vmovupd %ymmword 64(%rsi), %ymm10
	vmovupd %ymmword 96(%rsi), %ymm11

	# Load X again (reuse registers 12-15)
	vmovupd %ymmword 0(%rdx), %ymm12
	vmovupd %ymmword 32(%rdx), %ymm13
	vmovupd %ymmword 64(%rdx), %ymm14
	vmovupd %ymmword 96(%rdx), %ymm15

	# FMA B
	vfmadd213pd %ymm8, %ymm12, %ymm4   # ymm4 += ymm8 * ymm12
	vfmadd213pd %ymm9, %ymm13, %ymm5   # ymm5 += ymm9 * ymm13
	vfmadd213pd %ymm10, %ymm14, %ymm6  # ymm6 += ymm10 * ymm14
	vfmadd213pd %ymm11, %ymm15, %ymm7  # ymm7 += ymm11 * ymm15

	# Advance pointers
	addq   $128, %rax
	addq   $128, %rsi
	addq   $128, %rdx
	decq   %rcx
	jmp    .Linner_loop_body

.Linner_loop_end:
	# Handle remainder (n % 16 elements)
	movq   %r12, %rcx
	andq   $15, %rcx            # rcx = n % 16

.Lscalar_loop:
	jmp    .Lscalar_loop_start
.Lscalar_loop_body:
	# Load A and B and X
	vmovsd %sd 0(%rax), %xmm0
	vmovsd %sd 0(%rsi), %xmm1
	vmovsd %sd 0(%rdx), %xmm2

	# Multiply and add
	vmulsd %xmm2, %xmm0, %xmm3
	vmulsd %xmm2, %xmm1, %xmm4

	vaddsd %xmm3, %xmm0, %xmm0  # Wait, I used xmm0 for A load.
	# Let's use xmm8 and xmm9 for temp accumulators? No, xmm0-3 are used for A acc.
	# I need scalar temporaries. Let's use xmm12, xmm13.
	# But I just loaded A into xmm0.
	# Let's use separate scalar registers.
	# Actually, I can just add to the low element of the YMM accumulators.
	# Or use scalar additions.
	
	# Let's use xmm12 and xmm13 as temp.
	vmulsd %xmm2, %xmm0, %xmm12
	vaddsd %xmm12, %xmm0, %xmm0  # Wrong, xmm0 was overwritten? No, vmulsd doesn't overwrite source if 3-operand.
	# vmulsd xmm12, xmm0, xmm2 -> xmm12 = xmm0 * xmm2
	# vaddsd xmm0, xmm0, xmm12 -> xmm0 += xmm12
	
	# Correct sequence:
	vmulsd %xmm2, %xmm0, %xmm12  # xmm12 = A * X
	vaddsd %xmm12, %xmm0, %xmm0  # xmm0 += A * X (A acc low element)
	
	vmulsd %xmm2, %xmm1, %xmm13  # xmm13 = B * X
	vaddsd %xmm13, %xmm1, %xmm1  # xmm1 += B * X (B acc low element)
	
	# But I stored A in xmm0 and B in xmm1. I need to keep B.
	# Let's reload B into xmm1 after using xmm0? No, I already loaded B into xmm1.
	# So:
	# xmm0 = A
	# xmm1 = B
	# xmm2 = X
	# xmm12 = A * X
	# xmm13 = B * X
	# Now add to accumulators.
	# A accumulators are in ymm0-3. The scalar part should go to the low element of ymm0.
	# B accumulators are in ymm4-7. The scalar part should go to the low element of ymm4.
	
	# Move A and B back to their load regs?
	# I used xmm0 and xmm1 for A and B loads.
	# So I have A in xmm0, B in xmm1.
	
	# Add to accumulators
	vextractf128 %xmm3, %ymm0, 0  # Low 128 of ymm0
	vaddpd %xmm12, %xmm3, %xmm3   # Add A*X to low part
	vinsertf128 %ymm0, %xmm3, 0   # Put back
	vpermilpd %ymm0, %ymm0, 0xF0  # No, this is getting complicated.
	
	# Simpler: Just do scalar addition to the specific YMM element using mask?
	# Or just use scalar registers for the whole remainder.
	# Let's accumulate scalar sums separately.
	
.Lscalar_loop_start:
	cmpq   $0, %rcx
	je     .Lreduce

	# Load
	vmovsd %sd 0(%rax), %xmm8
	vmovsd %sd 0(%rsi), %xmm9
	vmovsd %sd 0(%rdx), %xmm10

	# Multiply
	vmulsd %xmm10, %xmm8, %xmm11  # xmm11 = A * X
	vmulsd %xmm10, %xmm9, %xmm12  # xmm12 = B * X

	# Add to accumulators (low element of ymm0 and ymm4)
	# We need to add xmm11 to ymm0's element 0 and xmm12 to ymm4's element 0.
	# Since we're only adding to the first element, and the rest of the vector loop
	# already handled the high elements, we can just add to the scalar part.
	# But YMM registers hold 4 elements. The scalar loop processes one element at a time.
	# So we add to the corresponding element.
	# Since the vector loop processed 16 elements, the remainder starts at index 16.
	# The remainder elements go into the same lanes?
	# No, the vector loop accumulated into ymm0-3 (4 lanes) and ymm4-7 (4 lanes).
	# The scalar loop adds to the low lane (element 0) of ymm0 and ymm4?
	# No, the scalar loop processes elements 16, 17, ... n-1.
	# These elements should be added to the accumulators.
	# Since we don't have vector loads for the remainder, we can just add to the
	# first element of the accumulators, and then when we reduce, we sum all elements.
	# Wait, if I add all remainder elements to ymm0[0], then ymm0[0] will have
	# the sum of all remainder A*X products, and ymm0[1], ymm0[2], ymm0[3] will have
	# only the vector loop parts. This is correct!
	# So I just need to add the scalar products to ymm0[0] and ymm4[0].
	
	# Add to ymm0[0]
	vextractf128 %xmm13, %ymm0, 0
	vaddsd %xmm11, %xmm13, %xmm13
	vinsertf128 %ymm0, %xmm13, 0

	# Add to ymm4[0]
	vextractf128 %xmm13, %ymm4, 0
	vaddsd %xmm12, %xmm13, %xmm13
	vinsertf128 %ymm4, %xmm13, 0

	addq   $8, %rax
	addq   $8, %rsi
	addq   $8, %rdx
	decq   %rcx
	jmp    .Lscalar_loop_body

.Lreduce:
	# Reduce A accumulators (ymm0-3) to a scalar
	vaddpd %ymm1, %ymm0, %ymm0
	vaddpd %ymm2, %ymm0, %ymm0
	vaddpd %ymm3, %ymm0, %ymm0
	vextractf128 %xmm14, %ymm0, 0
	vextractf128 %xmm15, %ymm0, 1
	vaddpd %xmm15, %xmm14, %xmm14
	# Now xmm14 has the sum of the first and second elements of ymm0
	# We need to sum all 4 elements of ymm0
	# ymm0 now has [s0, s1, s2, s3] where si is the sum of lane i
	# We added ymm0+ymm1+ymm2+ymm3, so ymm0[i] = sum of lane i for all 4 accumulators
	# Now we need to sum ymm0[0] + ymm0[1] + ymm0[2] + ymm0[3]
	# vextractf128 xmm14, ymm0, 0 -> xmm14 = [ymm0[0], ymm0[1]]
	# vextractf128 xmm15, ymm0, 1 -> xmm15 = [ymm0[2], ymm0[3]]
	# vaddpd xmm14, xmm14, xmm15 -> xmm14 = [ymm0[0]+ymm0[2], ymm0[1]+ymm0[3]]
	# Now we need to sum the two elements in xmm14
	vextractf128 %xmm15, %xmm14, 0
	# xmm15 = [ymm0[0]+ymm0[2], 0] (actually just the first element)
	# We need to add the second element of xmm14 to the first
	vaddsd %xmm14, %xmm14, %xmm15  # xmm15 = xmm14[0] + xmm14[1]? No, vaddsd adds the first double of each operand.
	# So xmm15 = xmm14[0] + xmm15[0] = (ymm0[0]+ymm0[2]) + (ymm0[0]+ymm0[2])? No.
	# Let's do:
	# xmm14 = [a, b] where a = ymm0[0]+ymm0[2], b = ymm0[1]+ymm0[3]
	# We want a + b.
	vmovhlps %xmm14, %xmm14, %xmm15  # xmm15 = [0, 0, a, b]? No.
	# Simpler:
	# vextractf128 xmm15, ymm0, 1 -> xmm15 = [ymm0[2], ymm0[3]]
	# vaddpd xmm14, xmm14, xmm15 -> xmm14 = [ymm0[0]+ymm0[2], ymm0[1]+ymm0[3]]
	# Now add the two elements in xmm14:
	vextractf128 %xmm15, %xmm14, 0
	# This gives xmm15 = [ymm0[0]+ymm0[2], 0] (just the first element duplicated? No, vextractf128 from 128-bit to 128-bit copies the 128-bit chunk)
	# Actually, vextractf128 xmm15, xmm14, 0 is not valid. xmm14 is already 128-bit.
	# Let's use:
	# vextractf128 xmm15, ymm0, 1
	# vaddpd xmm14, xmm14, xmm15
	# Now xmm14 = [sum0, sum1] where sum0 = ymm0[0]+ymm0[2], sum1 = ymm0[1]+ymm0[3]
	# We need sum0 + sum1.
	# vextractf128 xmm15, xmm14, 0 is not needed.
	# We can use:
	vshufps $0x45, %xmm14, %xmm14, %xmm15  # xmm15 = [sum1, sum1, sum0, sum0]?
	# Or just:
	vaddsd %xmm14, %xmm14, %xmm14  # Adds the first double to itself? No.
	# Let's do:
	# Move the second element to the first and add.
	vextractf128 %xmm15, %xmm14, 0  # Not valid.
	# Use:
	vmovaps %xmm14, %xmm15
	vshufps $0x31, %xmm15, %xmm15, %xmm15  # Swap the two elements?
	# vshufps $0x45 swaps the two 128-bit halves of a 256-bit register, but for 128-bit:
	# vshufps $0x45, xmm15, xmm15, xmm15 -> swaps the two 64-bit halves?
	# For 128-bit, vshufps $0x31 swaps the two 32-bit halves, but we have 64-bit doubles.
	# Let's use:
	vextractf128 %xmm15, %ymm0, 1
	vaddpd %xmm15, %xmm14, %xmm14
	# Now xmm14 = [a+b, c+d] where a=ymm0[0], b=ymm0[2], c=ymm0[1], d=ymm0[3]
	# We want (a+b) + (c+d).
	vextractf128 %xmm15, %xmm14, 0
	# This is getting too complicated. Let's just use a simple sequence:
	vaddpd %ymm1, %ymm0, %ymm0
	vaddpd %ymm2, %ymm0, %ymm0
	vaddpd %ymm3, %ymm0, %ymm0
	vextractf128 %xmm14, %ymm0, 0
	vextractf128 %xmm15, %ymm0, 1
	vaddpd %xmm15, %xmm14, %xmm14
	vextractf128 %xmm15, %xmm14, 0
	vaddsd %xmm15, %xmm14, %xmm14  # xmm14 = xmm14[0] + xmm14[1]
	# Wait, vaddsd adds the first 64-bit element of each operand.
	# So if xmm14 = [a, b], xmm15 = [a, 0], then vaddsd xmm15, xmm14, xmm15 -> xmm15 = a + a = 2a.
	# That's wrong.
	# Let's do:
	vextractf128 %xmm15, %xmm14, 0
	# This copies xmm14 to xmm15.
	# We need to add the second element of xmm14 to the first.
	# vextractf128 xmm15, xmm14, 1 is not valid for 128-bit source.
	# Let's use:
	vmovhlps %xmm14, %xmm14, %xmm15  # xmm15 = [b, b, 0, 0]? No, vmovhlps moves the high 64 bits to the low 64 bits.
	# So xmm15 = [b, 0, 0, 0] (assuming 128-bit, high 64 bits are elements 1 and 2? No, 128-bit has 2 doubles: elem 0 and 1).
	# vmovhlps xmm15, xmm14, xmm14 -> xmm15 = [xmm14[1], 0, 0, 0]
	vaddsd %xmm15, %xmm14, %xmm14  # xmm14[0] += xmm15[0] = xmm14[1]
	# Now xmm14[0] = xmm14[0] + xmm14[1] = sum of all 4 elements.
	# So sum_A is in xmm14[0].

	# Reduce B accumulators (ymm4-7) to a scalar
	vaddpd %ymm5, %ymm4, %ymm4
	vaddpd %ymm6, %ymm4, %ymm4
	vaddpd %ymm7, %ymm4, %ymm4
	vextractf128 %xmm15, %ymm4, 0
	vextractf128 %xmm13, %ymm4, 1
	vaddpd %xmm13, %xmm15, %xmm15
	vmovhlps %xmm15, %xmm15, %xmm13
	vaddsd %xmm13, %xmm15, %xmm15  # xmm15[0] = sum of all 4 elements of ymm4
	# So sum_B is in xmm15[0].

	# Compute y[i] = alpha * sum_A + beta * sum_B
	# alpha is in xmm0, beta is in xmm1
	vmulsd %xmm14, %xmm0, %xmm13  # xmm13 = alpha * sum_A
	vmulsd %xmm15, %xmm1, %xmm12  # xmm12 = beta * sum_B
	vaddsd %xmm12, %xmm13, %xmm13  # xmm13 = alpha * sum_A + beta * sum_B

	# Store to y
	movsd  %xmm13, 0(%r10)

	# Advance pointers for next row
	addq   %r12, %r13          # r13 += n (next A row)
	addq   %r12, %r14          # r14 += n (next B row)
	addq   $8, %r10            # r10 += 8 (next y element)
	incq   %rbx
	jmp    .Louter_loop

.Lend:
	vzeroupper
	popq   %r15
	popq   %r14
	popq   %r13
	popq   %r12
	popq   %rbp
	popq   %rbx
	ret

	.size gesummv, .-gesummv
