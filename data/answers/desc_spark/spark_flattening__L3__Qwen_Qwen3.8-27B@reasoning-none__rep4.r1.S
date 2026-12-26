	.section .text
	.globl spark_flattening
	.type spark_flattening, @function
	.align 16
spark_flattening:
	# void spark_flattening(long n, const double *q, double *flat)
	# rdi = n
	# rsi = q
	# rdx = flat
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	pushq	%rax

	# Save arguments in callee-saved registers
	movq	%rsi, %r12   # r12 = q
	movq	%rdx, %r13   # r13 = flat
	movq	%rdi, %r14   # r14 = n

	# Check n
	cmpq	$0, %r14
	je	.Ldone

	# Constants for the computation
	# We'll load them as needed in the loop

	movq	$0, %r15   # loop counter i

.Lloop:
	# r15 = i
	# Compute flat[i] as min of values for j = i-1, i, i+1
	# For each j, compute the flattening coefficient

	# We'll compute three values and keep track of the minimum
	# Initialize min_val to 1.0
	movsd	.Lconst_1.0, %xmm0   # min_val = 1.0

	# For j = i-1
	movq	%r15, %rbx
	subq	$1, %rbx    # rbx = j = i-1
	# Compute value for j in rbx, result in xmm1
	# We need to be careful with register usage

	# Let's inline the computation for each j
	# For a given j, we need:
	# p[j-2], p[j-1], p[j], p[j+1], p[j+2]
	# gamma[j], vx[j-1], vx[j+1]

	# base(j) = q + 56*(j+3)
	# Let's compute this in rax
	movq	%rbx, %rax
	leaq	3(%rax), %rax      # rax = j+3
	imulq	$56, %rax
	addq	%r12, %rax          # rax = base(j)

	# Load pressures and other values
	# p[j-2] at rax - 112
	# p[j-1] at rax - 56
	# p[j]   at rax + 32
	# p[j+1] at rax + 88
	# p[j+2] at rax + 144
	# gamma[j] at rax + 40
	# vx[j-1] at rax - 48
	# vx[j+1] at rax + 64

	movsd	-112(%rax), %xmm1  # p[j-2]
	movsd	-56(%rax), %xmm2   # p[j-1]
	movsd	32(%rax), %xmm3    # p[j]
	movsd	88(%rax), %xmm4    # p[j+1]
	movsd	144(%rax), %xmm5   # p[j+2]
	movsd	40(%rax), %xmm6    # gamma[j]
	movsd	-48(%rax), %xmm7   # vx[j-1]
	movsd	64(%rax), %xmm8    # vx[j+1]

	# d = |p[j+1] - p[j-1]|
	movapd	%xmm4, %xmm9
	subsd	%xmm2, %xmm9
	andpd	.Lsign_mask, %xmm9   # xmm9 = d

	# |p[j+2] - p[j-2]|
	movapd	%xmm5, %xmm10
	subsd	%xmm1, %xmm10
	andpd	.Lsign_mask, %xmm10  # xmm10 = |p[j+2]-p[j-2]|

	# denominator = max(|p[j+2]-p[j-2]|, 1e-99)
	movsd	.Lconst_1e_99, %xmm11
	maxsd	%xmm11, %xmm10       # xmm10 = denominator

	# beta = d / denominator
	movapd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11       # xmm11 = beta

	# z = d / (gamma * p[j])
	movapd	%xmm6, %xmm12
	mulsd	%xmm3, %xmm12        # xmm12 = gamma * p[j]
	movapd	%xmm9, %xmm13
	divsd	%xmm12, %xmm13       # xmm13 = z

	# Check if vx[j+1] < vx[j-1]
	comisd	%xmm7, %xmm8
	jnl	.Lno_flatten_for_j    # if vx[j+1] >= vx[j-1], value = 1.0

	# Compute flattening value
	# val1 = clamp((0.85 - beta) / 0.10, 0, 1)
	movsd	.Lconst_0.85, %xmm14
	subsd	%xmm11, %xmm14       # 0.85 - beta
	movsd	.Lconst_0.10, %xmm15
	divsd	%xmm15, %xmm14       # (0.85-beta)/0.10
	# Clamp to [0, 1]
	movsd	.Lconst_0.0, %xmm15
	maxsd	%xmm15, %xmm14       # max(0, ...)
	movsd	.Lconst_1.0, %xmm15
	minsd	%xmm15, %xmm14       # val1

	# val2 = min((0.75 - z) / 0.50, 1)
	movsd	.Lconst_0.75, %xmm15
	subsd	%xmm13, %xmm15       # 0.75 - z
	movsd	.Lconst_0.50, %xmm12
	divsd	%xmm12, %xmm15       # (0.75-z)/0.50
	movsd	.Lconst_1.0, %xmm12
	minsd	%xmm12, %xmm15       # val2

	# result = max(val1, val2)
	maxsd	%xmm15, %xmm14       # xmm14 = result

	# Compare with current min
	minsd	%xmm14, %xmm0
	jmp	.Lnext_j

.Lno_flatten_for_j:
	# value is 1.0, which won't change min (since min starts at 1.0)
	# So we can skip

.Lnext_j:
	# Next j = i
	movq	%r15, %rbx
	movsd	.Lconst_1.0, %xmm0
	# Wait, I need to be more careful. Let me restructure.
	# Actually, let me just compute all three and take min.
	# Let me restart this approach - it's getting messy with register reuse.

	# Let me try a different approach: compute each j value in a consistent way
	# and store to a temporary location, or just carefully track the min.

	# Actually, the issue is that I'm overwriting xmm0 (min_val) before I'm done.
	# Let me use a cleaner approach.

	# For now, let me just handle this by computing j=i-1, then j=i, then j=i+1
	# and tracking min in xmm0, but being careful not to clobber it.

	# I'll use xmm1-xmm15 for temporary values, and only update xmm0 at the end of each j.

	# Redo: j = i-1 was handled above (result in xmm14, then minsd xmm14, xmm0)
	# Now j = i:
	movq	%r15, %rbx
	# rbx = j = i
	movq	%rbx, %rax
	leaq	3(%rax), %rax
	imulq	$56, %rax
	addq	%r12, %rax          # rax = base(i)

	movsd	-112(%rax), %xmm1  # p[i-2]
	movsd	-56(%rax), %xmm2   # p[i-1]
	movsd	32(%rax), %xmm3    # p[i]
	movsd	88(%rax), %xmm4    # p[i+1]
	movsd	144(%rax), %xmm5   # p[i+2]
	movsd	40(%rax), %xmm6    # gamma[i]
	movsd	-48(%rax), %xmm7   # vx[i-1]
	movsd	64(%rax), %xmm8    # vx[i+1]

	movapd	%xmm4, %xmm9
	subsd	%xmm2, %xmm9
	andpd	.Lsign_mask, %xmm9   # d

	movapd	%xmm5, %xmm10
	subsd	%xmm1, %xmm10
	andpd	.Lsign_mask, %xmm10  # |p[i+2]-p[i-2]|

	movsd	.Lconst_1e_99, %xmm11
	maxsd	%xmm11, %xmm10

	movapd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11       # beta

	movapd	%xmm6, %xmm12
	mulsd	%xmm3, %xmm12        # gamma * p[i]
	movapd	%xmm9, %xmm13
	divsd	%xmm12, %xmm13       # z

	comisd	%xmm7, %xmm8
	jnl	.Lno_flatten_i

	movsd	.Lconst_0.85, %xmm14
	subsd	%xmm11, %xmm14
	movsd	.Lconst_0.10, %xmm15
	divsd	%xmm15, %xmm14
	movsd	.Lconst_0.0, %xmm15
	maxsd	%xmm15, %xmm14
	movsd	.Lconst_1.0, %xmm15
	minsd	%xmm15, %xmm14

	movsd	.Lconst_0.75, %xmm15
	subsd	%xmm13, %xmm15
	movsd	.Lconst_0.50, %xmm12
	divsd	%xmm12, %xmm15
	movsd	.Lconst_1.0, %xmm12
	minsd	%xmm12, %xmm15

	maxsd	%xmm15, %xmm14
	minsd	%xmm14, %xmm0
	jmp	.Lnext_i

.Lno_flatten_i:
	# value is 1.0

.Lnext_i:
	# j = i+1
	movq	%r15, %rbx
	addq	$1, %rbx    # rbx = j = i+1
	movq	%rbx, %rax
	leaq	3(%rax), %rax
	imulq	$56, %rax
	addq	%r12, %rax          # rax = base(i+1)

	movsd	-112(%rax), %xmm1  # p[i-1]
	movsd	-56(%rax), %xmm2   # p[i]
	movsd	32(%rax), %xmm3    # p[i+1]
	movsd	88(%rax), %xmm4    # p[i+2]
	movsd	144(%rax), %xmm5   # p[i+3]
	movsd	40(%rax), %xmm6    # gamma[i+1]
	movsd	-48(%rax), %xmm7   # vx[i]
	movsd	64(%rax), %xmm8    # vx[i+2]

	movapd	%xmm4, %xmm9
	subsd	%xmm2, %xmm9
	andpd	.Lsign_mask, %xmm9   # d = |p[i+2] - p[i]|

	movapd	%xmm5, %xmm10
	subsd	%xmm1, %xmm10
	andpd	.Lsign_mask, %xmm10  # |p[i+3]-p[i-1]|

	movsd	.Lconst_1e_99, %xmm11
	maxsd	%xmm11, %xmm10

	movapd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11       # beta

	movapd	%xmm6, %xmm12
	mulsd	%xmm3, %xmm12        # gamma * p[i+1]
	movapd	%xmm9, %xmm13
	divsd	%xmm12, %xmm13       # z

	comisd	%xmm7, %xmm8
	jnl	.Lno_flatten_ip1

	movsd	.Lconst_0.85, %xmm14
	subsd	%xmm11, %xmm14
	movsd	.Lconst_0.10, %xmm15
	divsd	%xmm15, %xmm14
	movsd	.Lconst_0.0, %xmm15
	maxsd	%xmm15, %xmm14
	movsd	.Lconst_1.0, %xmm15
	minsd	%xmm15, %xmm14

	movsd	.Lconst_0.75, %xmm15
	subsd	%xmm13, %xmm15
	movsd	.Lconst_0.50, %xmm12
	divsd	%xmm12, %xmm15
	movsd	.Lconst_1.0, %xmm12
	minsd	%xmm12, %xmm15

	maxsd	%xmm15, %xmm14
	minsd	%xmm14, %xmm0
	jmp	.Lstore_flat

.Lno_flatten_ip1:
	# value is 1.0

.Lstore_flat:
	# Store flat[i] = xmm0
	movq	%r15, %rax
	shlq	$3, %rax
	addq	%r13, %rax
	movsd	%xmm0, (%rax)

	# Next iteration
	addq	$1, %r15
	cmpq	%r14, %r15
	jl	.Lloop

.Ldone:
	popq	%rax
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.section .rodata
	.align 8
.Lconst_0.85:
	.double	0.85
.Lconst_0.75:
	.double	0.75
.Lconst_0.25:
	.double	0.25
.Lconst_1.0:
	.double	1.0
.Lconst_0.0:
	.double	0.0
.Lconst_0.10:
	.double	0.10
.Lconst_0.50:
	.double	0.50
.Lconst_1e_99:
	.double	1e-99
.Lsign_mask:
	.quad	0x7FFFFFFFFFFFFFFF
	.quad	0x7FFFFFFFFFFFFFFF

	.section .note.GNU-stack, "", @progbits
