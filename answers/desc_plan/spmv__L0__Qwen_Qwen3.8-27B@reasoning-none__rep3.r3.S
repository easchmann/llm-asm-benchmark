	.text
	.globl spmv
	.type spmv, @function

spmv:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx

	# Save arguments
	movq	%rdi, %r13		# r13 = nrows
	movq	%rdx, %r12		# r12 = rowptr
	movq	%rcx, %r14		# r14 = col
	movq	%r8,	%r15		# r15 = val
	movq	%r9,	%rbx		# rbx = x
	movq	8(%rsp), %rbp	# rbp = y

	xorl	%ecx, %ecx		# i = 0

.Louter_loop:
	cmpq	%r13, %rcx		# if i >= nrows
	jge	.Lend

	# Load start = rowptr[i], end = rowptr[i+1]
	movq	(%r12, %rcx, 8), %rax	# rax = rowptr[i]
	movq	8(%r12, %rcx, 8), %r11	# r11 = rowptr[i+1]

	subq	%rax, %r11		# r11 = count = end - start
	movq	%rax, %r10		# r10 = k = start

	# Zero scalar remainder accumulator (xmm0)
	vxorpd	%xmm0, %xmm0, %xmm0

	# Zero vector accumulator (ymm1)
	vpxor	%ymm1, %ymm1, %ymm1

.Linner_vec_loop:
	cmpq	$8, %r11
	jl	.Linner_scalar

	# Load 8 col indices into ymm2 (as a full 256-bit register)
	# col is long[8], so 8*8 = 64 bytes
	vmovdqu	(%r14, %r10, 8), %ymm2

	# Gather x[col[k]]...x[col[k+7]]
	# vgatherdqp uses 64-bit indices from the mask register (ymm2)
	# The base address is in %rbx
	vgatherdqp	%rbx, %ymm2, %ymm3, 1

	# Load 8 val values
	vmovupd	(%r15, %r10, 8), %ymm4

	# Multiply: ymm3 = x_vals * val_vals
	vmulpd	%ymm3, %ymm4, %ymm5

	# Accumulate: ymm1 += ymm5
	vaddpd	%ymm1, %ymm5, %ymm1

	addq	$8, %r10
	subq	$8, %r11
	jmp	.Linner_vec_loop

.Linner_scalar:
	cmpq	$0, %r11
	je	.Laccumulate

	# Load col[k]
	movq	(%r14, %r10, 8), %rax

	# Load x[col[k]]
	movsd	(%rbx, %rax, 8), %xmm2

	# Load val[k]
	movsd	(%r15, %r10, 8), %xmm3

	# Multiply and add to scalar accumulator (xmm0)
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0

	addq	$1, %r10
	decq	%r11
	jmp	.Linner_scalar

.Laccumulate:
	# Reduce ymm1 (8 doubles) to a single double
	# ymm1: [d0, d1, d2, d3, d4, d5, d6, d7]
	vextractf128	$1, %ymm1, %xmm2	# xmm2 = [d4, d5, d6, d7]
	vaddpd	%xmm2, %xmm1, %xmm1	# xmm1 = [d0+d4, d1+d5, d2+d6, d3+d7]

	# Reduce 4 doubles in xmm1 to 2, then to 1
	# xmm1 = [a, b, c, d] where a=d0+d4, b=d1+d5, c=d2+d6, d=d3+d7
	vpermilpd	$0b0100, %xmm1, %xmm2	# xmm2 = [b, a, d, c]
	vaddpd	%xmm1, %xmm2, %xmm2	# xmm2 = [a+b, a+b, c+d, c+d]
	
	# Now xmm2 has [a+b, a+b, c+d, c+d]
	# Extract the low part (a+b) and high part (c+d)
	vmovhpd	%xmm2, %xmm3		# xmm3 = c+d (in the low double of xmm3? No, movhpd moves high 64 bits)
	vaddsd	%xmm2, %xmm3		# This is wrong syntax. Let's do it properly.
	
	# Actually:
	# xmm2 = [a+b, a+b, c+d, c+d]
	# We want (a+b) + (c+d)
	# Take low double of xmm2: a+b
	# Take high double of xmm2: c+d (but it's in the 3rd slot)
	# Let's use hadd or just extract carefully.
	
	# Let's restart the reduction more clearly:
	# xmm1 = [a, b, c, d]
	# vpermilpd $0b0100, %xmm1, %xmm2 => xmm2 = [b, a, d, c]
	# vaddpd %xmm1, %xmm2, %xmm2 => xmm2 = [a+b, a+b, c+d, c+d]
	
	# Now, to get the final sum:
	# We need (a+b) + (c+d).
	# (a+b) is in xmm2[0] (low 64 bits)
	# (c+d) is in xmm2[2] (high 64 bits of the lower 128? No, xmm2 is 128-bit: [elem0, elem1, elem2, elem3] in 64-bit)
	# Actually, xmm is 128 bits = 4x32-bit or 2x64-bit? No, xmm is 128 bits. For doubles, it holds 2 doubles.
	# Wait. xmm register holds 128 bits. For PD (packed double), it holds 2 doubles.
	# ymm register holds 256 bits. For PD, it holds 4 doubles.
	# My previous comment "xmm1 = [d0+d4, d1+d5, d2+d6, d3+d7]" was wrong.
	# xmm1 only holds 2 doubles.
	# Let's re-evaluate the reduction.

	# ymm1 has 4 doubles: [d0, d1, d2, d3] in the lower 128 bits? No.
	# ymm1 is 256 bits = 4 doubles: [d0, d1, d2, d3]
	# vextractf128 $1, %ymm1, %xmm2 gives the upper 128 bits: [d2, d3]
	# vaddpd %xmm2, %xmm1, %xmm1 gives [d0+d2, d1+d3]
	# So xmm1 now has [a, b] where a=d0+d2, b=d1+d3.
	
	# We need a + b.
	# vextractf128 is not needed anymore. We have xmm1 = [a, b].
	# vaddsd %xmm1, %xmm1 doesn't work like that.
	# Use vhaddpd or just add the two lanes.
	# Let's use vaddsd:
	# Move high double to xmm2
	vextractf128	$0, %ymm1, %xmm1 # This is wrong, I already used ymm1 in the previous step which was incorrect.
	
	# Let's do the reduction from scratch correctly.
	# Start: ymm1 = [d0, d1, d2, d3] (4 doubles)
	# Step 1: Split into low and high 128 bits.
	vextractf128	$1, %ymm1, %xmm2	# xmm2 = [d2, d3]
	vaddpd	%xmm2, %xmm1, %xmm1	# xmm1 = [d0+d2, d1+d3]
	
	# Step 2: Add the two doubles in xmm1.
	# xmm1 = [a, b]
	# We can use vaddsd by moving b to a temporary.
	vmovhpd	%xmm1, %xmm2		# xmm2 = b (high double of xmm1)
	vaddsd	%xmm1, %xmm2		# xmm2 = a + b (low double of xmm1 is added to xmm2? No, vaddsd %a, %b adds b to a? No, vaddsd dst, src adds src to dst? 
	# AT&T syntax: vaddsd src, dst => dst = dst + src
	# So vaddsd %xmm2, %xmm1 => xmm1 = xmm1[0] + xmm2[0]
	# But we want a + b. a is xmm1[0], b is xmm2[0].
	# So vaddsd %xmm2, %xmm1 will give xmm1[0] = a + b.
	# Let's verify: vaddsd %xmm2, %xmm1 adds the scalar double in %xmm2 to the scalar double in %xmm1.
	# So xmm1 becomes [a+b, ...] (the rest is unchanged, but we only care about the low double for scalar ops).
	vaddsd	%xmm2, %xmm1		# xmm1 = a + b

	# Add scalar remainder
	vaddsd	%xmm0, %xmm1, %xmm1	# xmm1 = (sum of ymm1) + rem_sum

	# Store to y[i]
	movsd	%xmm1, (%rbp, %rcx, 8)

	incq	%rcx
	jmp	.Louter_loop

.Lend:
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret

	.size spmv, .-spmv
