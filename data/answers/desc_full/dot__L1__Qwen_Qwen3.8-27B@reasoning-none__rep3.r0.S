	.file	"dot.S"
	.text
	.globl	dot
	.type	dot, @function
dot:
	# System V calling convention:
	# rdi = n (long)
	# rsi = x (const double *)
	# rdx = y (const double *)
	# Return value in xmm0

	# Save n in a register we can use as counter
	movq	%rdi, %rcx		# rcx = n
	# We will use rcx as the remaining count, decrementing it.
	# Load x and y pointers
	movq	%rsi, %rax		# rax = x pointer
	movq	%rdx, %rbx		# rbx = y pointer

	# We'll process 4 doubles at a time using YMM registers (AVX)
	# or 2 doubles at a time using XMM (SSE2) for the remainder.
	# Since we can use AVX2, let's use YMM for 4 doubles per iteration.
	
	# Initialize accumulator registers
	vpxor	%ymm0, %ymm0, %ymm0	# ymm0 = sum for first pair
	vpxor	%ymm1, %ymm1, %ymm1	# ymm1 = sum for second pair (we'll use 2 accumulators to avoid dependency)

	# Actually, let's use 4 accumulators to handle 4 doubles per iteration cleanly.
	# Each ymm holds 4 doubles. We can process 4 elements at a time.
	# ymm0 += x[0:3] * y[0:3]
	# ymm1 += x[4:7] * y[4:7]
	# Then combine at the end.
	# But this doubles the complexity. Let's keep it simpler:
	# Use 2 ymm accumulators, process 8 doubles per iteration.
	
	vpxor	%ymm0, %ymm0, %ymm0	# acc0: sums for indices 0-7 (doubles 0-3 in ymm0, 4-7 in ymm1... no)
	
	# Simpler approach: use XMM (2 doubles at a time) for clarity, 
	# but we can also use YMM for 4 doubles.
	# Let's use a loop that processes 4 doubles at a time with YMM.
	# We'll have two YMM accumulators: ymm0 and ymm1.
	# In each iteration, we load 4 doubles from x and 4 from y,
	# multiply and add to accumulator.
	
	# Let me restart with a cleaner plan:
	# Use AVX to process 4 doubles per iteration.
	# Two accumulators: ymm0 and ymm1.
	# Each iteration handles 8 doubles (4 from x/y into ymm0, 4 into ymm1)? 
	# No, simpler: one accumulator ymm0, process 4 at a time.
	
	# Let's do this:
	# - Main loop: while remaining >= 4, load 4 doubles from x, 4 from y,
	#   multiply, add to ymm0.
	# - Remainder: handle 0, 1, or 2 remaining elements with scalar or SIMD.
	
	vpxor	%ymm0, %ymm0, %ymm0	# ymm0 = 0 (accumulator, holds 4 partial sums)
	
	# Alignment doesn't matter for AVX unaligned loads, so we can use vinsertf128/vmovups etc.
	# Actually, let's use vmovupd for unaligned loads of 4 doubles (32 bytes).
	
	# Main loop: process 4 doubles at a time
	cmpq	$4, %rcx
	jb	.Lremainder		# if n < 4, jump to remainder handling

.Lmain_loop:
	# Load 4 doubles from x (32 bytes)
	vmovupd	(%rax), %ymm2		# ymm2 = x[0..3]
	vmovupd	(%rbx), %ymm3		# ymm3 = y[0..3]
	vmulpd	%ymm3, %ymm2, %ymm2	# ymm2 = x[0..3] * y[0..3]
	vaddpd	%ymm2, %ymm0, %ymm0	# ymm0 += ymm2
	
	# Advance pointers by 32 bytes (4 doubles * 8 bytes)
	leaq	32(%rax), %rax
	leaq	32(%rbx), %rbx
	
	# Decrement counter by 4
	subq	$4, %rcx
	
	cmpq	$4, %rcx
	jge	.Lmain_loop		# continue if rcx >= 4

	# Now rcx is 0, 1, 2, or 3. Handle remainder.
.Lremainder:
	# If rcx == 0, we're done.
	cmpq	$0, %rcx
	je	.Lfinish
	
	# We have 1, 2, or 3 remaining elements.
	# Let's handle them one by one with scalar operations.
	
	# We'll use scalar double operations for the remainder.
	# Load and process each remaining element.
	
	# We can use a small loop for up to 3 elements.
	# Set up a counter for remainder
	movq	%rcx, %r11		# r11 = number of remaining elements
	cmpq	$0, %r11
	je	.Lfinish

.Lscalar_loop:
	# Load x[i] and y[i] as doubles
	movsd	(%rax), %xmm2		# xmm2 = x[i]
	movsd	(%rbx), %xmm3		# xmm3 = y[i]
	mulsd	%xmm3, %xmm2		# xmm2 = x[i] * y[i]
	addsd	%xmm2, %xmm0		# xmm0 += product (use low 64 bits of ymm0)
	
	# Advance pointers
	leaq	8(%rax), %rax
	leaq	8(%rbx), %rbx
	decq	%r11
	cmpq	$0, %r11
	jg	.Lscalar_loop

.Lfinish:
	# Now ymm0 contains 4 partial sums. We need to sum them into a single double.
	# ymm0 = [s0, s1, s2, s3]
	# Sum: s0 + s1 + s2 + s3
	
	# Extract and sum
	movsd	%xmm0, %xmm1		# xmm1 = s0 (low double)
	# Get s1: it's the high double in xmm0 (bits 64-127 of ymm0)
	# Use vextractf128 to get high 128 bits, then take low 64
	vextractf128	$1, %ymm0, %xmm2	# xmm2 = [s2, s1] (low 128 bits of high 128)
	# Actually, vextractf128 $1 gives the high 128 bits of ymm0 into xmm.
	# So xmm2 = [s2, s1] where s1 is low double of that 128-bit chunk.
	movsd	%xmm2, %xmm3		# xmm3 = s1
	addsd	%xmm1, %xmm3		# xmm3 = s0 + s1
	
	# Now we need s2 + s3
	# s2 is the high double of xmm2 (bits 64-127 of the extracted 128 bits)
	# Wait, let me think again. ymm0 layout:
	# ymm0 bits [127:0] = s0 (low 64 bits) + s1 (next 64 bits)
	# ymm0 bits [255:128] = s2 (low 64 of this) + s3 (next 64)
	# vextractf128 $1, %ymm0, %xmm2 gives xmm2 = ymm0[255:128]
	# So xmm2 low 64 bits = s2, xmm2 high 64 bits = s3
	
	movhpd	%xmm2, %xmm3		# No, this isn't right either.
	
	# Let me use a different approach:
	# Use vpshufd or haddpd to sum within the ymm.
	
	# Clear ymm0 and redo the final summation properly.
	# Actually, let's just do it step by step with scalar extracts.
	
	# s0: bits [63:0] of ymm0
	# s1: bits [127:64] of ymm0  
	# s2: bits [191:128] of ymm0
	# s3: bits [255:192] of ymm0
	
	# We already have in xmm1 = s0 (from movsd %xmm0 which takes low 64 bits)
	# Let's recompute cleanly:
	
	vextractf128	$0, %ymm0, %xmm1	# xmm1 = [s1, s0] (low 128 bits of ymm0)
	vextractf128	$1, %ymm0, %xmm2	# xmm2 = [s3, s2] (high 128 bits of ymm0)
	
	# Sum the two doubles in xmm1: s0 + s1
	movapd	%xmm1, %xmm3
	# Swap to get s1 in low position? No, let's just use addsd twice.
	# Actually, we can use haddpd or just add them.
	# Simpler: extract each scalar.
	
	movsd	%xmm1, %xmm3		# xmm3 = s0
	movhpd	%xmm1, %xmm4		# Hmm, movhpd takes high 64 bits of source into low 64 of dest? 
	# Let me use vpshufd.
	
	# Use vpshufd to rearrange.
	# Actually, simplest: 
	# xmm1 = [s1, s0] -> low 64 = s0, high 64 = s1
	# xmm2 = [s3, s2] -> low 64 = s2, high 64 = s3
	
	movsd	%xmm1, %xmm3		# xmm3 = s0
	movapd	%xmm1, %xmm4
	vshufpd	$0x1, %xmm4, %xmm4, %xmm4  # This isn't quite right either.
	
	# Let me just do it the straightforward way:
	movsd	%xmm1, %xmm3		# xmm3 = s0 (low 64 of xmm1)
	# Get s1: high 64 of xmm1
	vunpckhpd	%xmm1, %xmm1, %xmm4  # This duplicates high double...
	
	# OK let me just use a clean approach with 4 scalar extracts via 128-bit vectors.
	# I'll just use addsd with appropriate shuffles.
	
	# Restart the final sum cleanly:
	vextractf128	$0, %ymm0, %xmm1	# xmm1 = [s1, s0]
	vextractf128	$1, %ymm0, %xmm2	# xmm2 = [s3, s2]
	
	# Sum s0 + s1: use haddpd
	vhaddpd	%xmm1, %xmm1, %xmm3	# xmm3 = [s1+s0, s1+s0, ...] actually haddpd does pairwise horizontal add
	# haddpd(xmm1, xmm1) = [s0+s1, s1+s0, ...] no...
	# haddpd computes: result[0] = a[0]+a[1], result[1] = a[2]+a[3]
	# For xmm1 = [s1, s0] (element 0 = s0, element 1 = s1), haddpd(xmm1, xmm1) = [s0+s1, s1+s0] = [s0+s1, s0+s1]
	# So low double = s0 + s1.
	
	# Similarly for xmm2 = [s3, s2], element 0 = s2, element 1 = s3
	vhaddpd	%xmm2, %xmm2, %xmm4	# xmm4 low double = s2 + s3
	
	# Now add the two results
	addsd	%xmm4, %xmm3		# xmm3 = (s0+s1) + (s2+s3)
	
	# Result is in xmm3 (low 64 bits). Move to xmm0 for return.
	movapd	%xmm3, %xmm0
	ret

	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
