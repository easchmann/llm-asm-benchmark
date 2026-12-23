	.text
	.globl mvt
	.type mvt, @function
	.p2align 4

mvt:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Argument mapping:
	# rdi = n
	# rsi = x1
	# rdx = x2
	# rcx = y_1
	# r8  = y_2
	# r9  = A

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = x1
	movq	%rdx, %r14		# r14 = x2
	movq	%rcx, %r15		# r15 = y_1
	movq	%r8,  %rbx		# rbx = y_2
	movq	%r9,  %rbp		# rbp = A

	cmpq	$1, %r12
	jl		.Ldone		# n must be at least 1, but handle gracefully

	movq	$0, %rax		# i = 0

.Louter_loop:
	# i is in rax
	# Compute row offset for A: i * n * 8
	movq	%r12, %rcx		# rcx = n
	imulq	%rax, %rcx		# rcx = i * n
	salq	$3, %rcx		# rcx = i * n * 8

	# Pointers for this iteration
	leaq	(%rbp, %rcx), %rdi	# rdi = &A[i*n] (start of row i)
	leaq	(%r15), %rsi		# rsi = y_1 (will be incremented)
	leaq	(%rbx), %r8		# r8 = y_2 (will be incremented)

	# j counter (remaining)
	movq	%r12, %r9		# r9 = n (remaining elements in row)

	# Accumulators
	vxorpd	%ymm4, %ymm4		# acc1 for x1 (dot product)
	vxorpd	%ymm5, %ymm5		# acc2 for x2 (dot product)
	vxorpd	%xmm0, %xmm0		# rem1 scalar remainder
	vxorpd	%xmm1, %xmm1		# rem2 scalar remainder

	# --- Inner Vector Loop (process 8 doubles at a time) ---
.Lvec_loop:
	cmpq	$8, %r9
	jb		.Lscalar_loop

	# Load 8 doubles from A row: A[i*n + j ... j+7]
	# rdi points to current A element
	vmovupd	(%rdi), %ymm2

	# Load 8 doubles from y_1: y_1[j ... j+7]
	vmovupd	(%rsi), %ymm3

	# Multiply and add to acc1
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4

	# Load 8 doubles from y_2: y_2[j ... j+7]
	vmovupd	(%r8), %ymm6

	# Load 8 doubles from A column: A[j*n + i ... (j+7)*n + i]
	# We need to gather these.
	# Calculate base index for gather: j * n + i
	# j = n - r9
	movq	%r12, %rcx
	subq	%r9, %rcx		# rcx = j
	imulq	%r12, %rcx		# rcx = j * n
	addq	%rax, %rcx		# rcx = j * n + i
	salq	$3, %rcx		# rcx = (j * n + i) * 8 (byte offset)

	# Stride for gather: n * 8
	movq	%r12, %rdx
	salq	$3, %rdx		# rdx = n * 8

	# Build index vector for gather
	# We need indices: base, base+stride, ..., base+7*stride
	# Use scalar loads if gather is too complex or slow, but let's try gather.
	# However, generating 64-bit index vectors efficiently in AVX2 is tricky without overflow.
	# Given the complexity and potential overflow issues with large n, we will use 8 scalar loads
	# for the A column part to ensure correctness for all n values.
	
	# Load 8 elements from A column i, rows j to j+7
	# Address = A + (k*n + i)*8 for k = j..j+7
	movq	%r12, %r10		# r10 = n
	movq	%rax, %r11		# r11 = i

	# We will load into ymm7
	vmovupd	(%rbp, %rcx), %xmm7	# first element
	# Next elements: add stride
	addq	%rdx, %rcx
	vmovupd	(%rbp, %rcx), %xmm8	# second
	addq	%rdx, %rcx
	vmovupd	(%rbp, %rcx), %xmm9	# third
	addq	%rdx, %rcx
	vmovupd	(%rbp, %rcx), %xmm10	# fourth
	# Combine first 4 into ymm7
	vmovupd	%xmm7, %ymm7
	vinsertf128	$1, %xmm8, %ymm7, %ymm7
	vinsertf128	$1, %xmm9, %ymm7, %ymm7	# Wait, vinsertf128 only inserts 128 bits.
	# Let's load 4 into xmm0 and 4 into xmm1, then combine.
	# Reset approach for column load:
	vxorpd	%ymm7, %ymm7
	movq	%r12, %r10		# n
	movq	%rax, %r11		# i
	
	# k = j
	movq	%r12, %rcx
	subq	%r9, %rcx		# j
	imulq	%r12, %rcx
	addq	%rax, %rcx
	salq	$3, %rcx		# offset0
	vmovupd	(%rbp, %rcx), %xmm2
	addq	%rdx, %rcx		# offset1
	vmovupd	(%rbp, %rcx), %xmm3
	addq	%rdx, %rcx		# offset2
	vmovupd	(%rbp, %rcx), %xmm4
	addq	%rdx, %rcx		# offset3
	vmovupd	(%rbp, %rcx), %xmm5
	# Pack into ymm6 (temp) or ymm7? ymm6 has y_2. Let's use ymm0, ymm1 for temps?
	# ymm0, ymm1 are free.
	vmovupd	%xmm2, %ymm0
	vinsertf128	$1, %xmm3, %ymm0, %ymm0
	vmovupd	%xmm4, %ymm1
	vinsertf128	$1, %xmm5, %ymm1, %ymm1
	vperm2f128	$0x20, %ymm0, %ymm1, %ymm2	# ymm2 = [elem3, elem2, elem1, elem0]
	# Wait, vperm2f128 $0x20 puts 1st 128 of ymm1 in low, 1st of ymm0 in high?
	# Let's check: vperm2f128 {imm8}, v1, v2, v3
	# If imm=0x20: [v2[63:0] | v2[127:64] | v1[63:0] | v1[127:64]]? No.
	# Standard interleave:
	# ymm0 has [elem3, elem2] in high 128? No.
	# vmovupd xmm2 -> ymm0: [elem0, 0, 0, 0] (low 64 bits set)
	# vinsertf128 $1, xmm3, ymm0 -> ymm0: [elem3, elem2] in high 128?
	# x86 is little endian. xmm3 loaded from offset1 has elem1.
	# So ymm0 high 128 = elem1, elem0? No.
	# Let's simplify: Just load 8 scalars into ymm7 using 8 separate vmovupd into 128-bit chunks?
	# Actually, we can just do 8 vmovupd into 8 xmm registers and then 4 vaddpd? No.
	# Let's just do 8 scalar FMA operations for the column part. It's simpler and safe.
	# We already have y_2 in ymm6.
	# Extract y_2 elements? Or just load A elements and multiply with y_2 elements.
	# Since we are already unrolling 8, let's do 8 scalar multiplies and adds.
	
	# Load y_2 elements into xmm0..xmm3?
	# We have ymm6.
	# Let's just load A column scalars and multiply with y_2 scalars.
	
	# Reset accumulators for this block? No, we add to ymm5.
	# Let's use a temporary ymm for the products of the column.
	vxorpd	%ymm3, %ymm3	# temp for column products
	
	# k=0
	movq	%r12, %rcx
	subq	%r9, %rcx		# j
	imulq	%r12, %rcx
	addq	%rax, %rcx
	salq	$3, %rcx
	vmovupd	(%rbp, %rcx), %xmm0
	vmulsd	%xmm0, %xmm6, %xmm0	# y_2[0] is in xmm6 (low 64 bits of ymm6? No, ymm6 is 256-bit)
	# We need to extract y_2[0..7] or just load them individually.
	# It is easier to just load y_2[0..7] into xmm0..xmm3 as well?
	# Let's stick to vectorized where possible.
	# For the column, we will load 8 A values into xmm0, xmm1, xmm2, xmm3 (2 each) and y_2 into xmm0, xmm1, xmm2, xmm3 (2 each)?
	# No, let's just do 8 scalar loads for A and 8 scalar loads for y_2, multiply and add to ymm5.
	# This is O(8) scalar ops.
	
	vxorpd	%ymm3, %ymm3	# Clear temp for column dot product
	
	# j_start = n - r9
	movq	%r12, %rcx
	subq	%r9, %rcx		# j_start
	movq	%rcx, %r10		# save j_start

	# Unroll 8 iterations
	# k=0
	imulq	%r12, %r10, %rdx	# rdx = j*n
	addq	%rax, %rdx
	salq	$3, %rdx
	vmovupd	(%rbp, %rdx), %xmm0
	vmovupd	(%rbx, %rcx, 8, 1), %xmm1	# y_2[j]
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm3

	# k=1
	leaq	1(%r10), %r10
	imulq	%r12, %r10, %rdx
	addq	%rax, %rdx
	salq	$3, %rdx
	vmovupd	(%rbp, %rdx), %xmm0
	vmovupd	(%rbx, %rcx, 8, 1), %xmm1
	leaq	1(%rcx), %rcx
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm3

	# k=2
	leaq	1(%r10), %r10
	imulq	%r12, %r10, %rdx
	addq	%rax, %rdx
	salq	$3, %rdx
	vmovupd	(%rbp, %rdx), %xmm0
	vmovupd	(%rbx, %rcx, 8, 1), %xmm1
	leaq	1(%rcx), %rcx
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm3

	# k=3
	leaq	1(%r10), %r10
	imulq	%r12, %r10, %rdx
	addq	%rax, %rdx
	salq	$3, %rdx
	vmovupd	(%rbp, %rdx), %xmm0
	vmovupd	(%rbx, %rcx, 8, 1), %xmm1
	leaq	1(%rcx), %rcx
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm3

	# k=4
	leaq	1(%r10), %r10
	imulq	%r12, %r10, %rdx
	addq	%rax, %rdx
	salq	$3, %rdx
	vmovupd	(%rbp, %rdx), %xmm0
	vmovupd	(%rbx, %rcx, 8, 1), %xmm1
	leaq	1(%rcx), %rcx
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm3

	# k=5
	leaq	1(%r10), %r10
	imulq	%r12, %r10, %rdx
	addq	%rax, %rdx
	salq	$3, %rdx
	vmovupd	(%rbp, %rdx), %xmm0
	vmovupd	(%rbx, %rcx, 8, 1), %xmm1
	leaq	1(%rcx), %rcx
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm3

	# k=6
	leaq	1(%r10), %r10
	imulq	%r12, %r10, %rdx
	addq	%rax, %rdx
	salq	$3, %rdx
	vmovupd	(%rbp, %rdx), %xmm0
	vmovupd	(%rbx, %rcx, 8, 1), %xmm1
	leaq	1(%rcx), %rcx
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm3

	# k=7
	leaq	1(%r10), %r10
	imulq	%r12, %r10, %rdx
	addq	%rax, %rdx
	salq	$3, %rdx
	vmovupd	(%rbp, %rdx), %xmm0
	vmovupd	(%rbx, %rcx, 8, 1), %xmm1
	leaq	1(%rcx), %rcx
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm3

	# Add column dot product (in xmm3) to ymm5 accumulator
	# xmm3 has the sum in lane 0.
	vextractf128	$0, %ymm5, %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vinsertf128	$0, %xmm4, %ymm5, %ymm5

	# Update pointers
	addq	$64, %rdi		# A row pointer += 64
	addq	$64, %rsi		# y_1 pointer += 64
	addq	$64, %r8		# y_2 pointer += 64
	subq	$8, %r9		# remaining -= 8

	jmp	.Lvec_loop

.Lscalar_loop:
	cmpq	$0, %r9
	jle		.Lreduce

.Lscalar_body:
	# Process one element
	# j = n - r9
	movq	%r12, %rcx
	subq	%r9, %rcx		# j

	# x1 part: A[i*n + j] * y_1[j]
	imulq	%r12, %rcx, %rdx
	addq	%rax, %rdx
	salq	$3, %rdx
	vmovupd	(%rbp, %rdx), %xmm2
	vmovupd	(%r15, %rcx, 8, 1), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	# x2 part: A[j*n + i] * y_2[j]
	imulq	%r12, %rcx, %rdx
	addq	%rax, %rdx
	salq	$3, %rdx
	vmovupd	(%rbp, %rdx), %xmm2
	vmovupd	(%rbx, %rcx, 8, 1), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	decq	%r9
	jne		.Lscalar_body

.Lreduce:
	# Reduce ymm4 (x1 vector accumulator)
	vextractf128	$1, %ymm4, %xmm2
	vaddpd	%xmm2, %xmm4, %xmm4
	vpermilpd	$0x5, %xmm4, %xmm2
	vaddpd	%xmm2, %xmm4, %xmm4
	vpermilpd	$0x1, %xmm4, %xmm2
	vaddpd	%xmm2, %xmm4, %xmm4
	# Add remainder
	vaddsd	%xmm0, %xmm4, %xmm4

	# Update x1[i]
	movq	%rax, %rdx
	salq	$3, %rdx
	vmovupd	(%r13, %rdx), %xmm2
	vaddsd	%xmm4, %xmm2, %xmm2
	vmovupd	%xmm2, (%r13, %rdx)

	# Reduce ymm5 (x2 vector accumulator)
	# Note: ymm5 has the sum in lane 0 from our scalar additions, but other lanes are from vector adds?
	# Wait, in the vector loop, we added the column sum only to lane 0 of ymm5.
	# The other lanes of ymm5 contain garbage from previous vector adds?
	# No, in the vector loop, we did NOT add vector products to ymm5.
	# We only added the scalar column sum to lane 0 of ymm5.
	# The vectorized part of x2 was done via scalar unroll in the "vec_loop" body (lines ~150-200).
	# So ymm5 only has meaningful data in lane 0?
	# No, look at the code: I did NOT vectorize the x2 part in the vec_loop. I used scalar unroll.
	# So ymm5 was initialized to 0. Then in each vec iteration, I added the scalar sum of 8 products to lane 0.
	# So ymm5 lane 0 contains the total dot product for x2.
	# Therefore, we don't need to reduce ymm5. Just take lane 0.
	
	# However, if we had vectorized x2, we would need to reduce.
	# Since we used scalar unroll for x2 column, ymm5[0] is the sum.
	# Add remainder
	vaddsd	%xmm1, %xmm5, %xmm5	# xmm5 low 64 bits is the sum

	# Update x2[i]
	movq	%rax, %rdx
	salq	$3, %rdx
	vmovupd	(%r14, %rdx), %xmm2
	vaddsd	%xmm5, %xmm2, %xmm2
	vmovupd	%xmm2, (%r14, %rdx)

	# Next i
	incq	%rax
	cmpq	%r12, %rax
	jl		.Louter_loop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.note.GNU-stack, "", @progbits
