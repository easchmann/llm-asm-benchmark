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

	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	# Save n in r12 as remaining count
	movq	%rdi, %r12		# r12 = n

	# Load x and y pointers into callee-saved registers
	movq	%rsi, %r13		# r13 = x pointer
	movq	%rdx, %r14		# r14 = y pointer

	# Initialize accumulator with zeros
	vpxor	%ymm0, %ymm0, %ymm0	# ymm0 = 0 (accumulator, holds 4 partial sums)

	# Main loop: process 4 doubles at a time
	cmpq	$4, %r12
	jb	.Lremainder		# if n < 4, jump to remainder handling

.Lmain_loop:
	# Load 4 doubles from x (32 bytes)
	vmovupd	(%r13), %ymm2		# ymm2 = x[0..3]
	vmovupd	(%r14), %ymm3		# ymm3 = y[0..3]
	vmulpd	%ymm3, %ymm2, %ymm2	# ymm2 = x[0..3] * y[0..3]
	vaddpd	%ymm2, %ymm0, %ymm0	# ymm0 += ymm2

	# Advance pointers by 32 bytes (4 doubles * 8 bytes)
	leaq	32(%r13), %r13
	leaq	32(%r14), %r14

	# Decrement counter by 4
	subq	$4, %r12

	cmpq	$4, %r12
	jge	.Lmain_loop		# continue if r12 >= 4

	# Now r12 is 0, 1, 2, or 3. Handle remainder.
.Lremainder:
	# If r12 == 0, we're done.
	cmpq	$0, %r12
	je	.Lfinish

	# We have 1, 2, or 3 remaining elements.
	# Handle them one by one with scalar operations.

	# We'll use scalar double operations for the remainder.
	# Load and process each remaining element.

	# We can use a small loop for up to 3 elements.
	# Set up a counter for remainder
	movq	%r12, %r11		# r11 = number of remaining elements
	cmpq	$0, %r11
	je	.Lfinish

.Lscalar_loop:
	# Load x[i] and y[i] as doubles
	movsd	(%r13), %xmm2		# xmm2 = x[i]
	movsd	(%r14), %xmm3		# xmm3 = y[i]
	mulsd	%xmm3, %xmm2		# xmm2 = x[i] * y[i]
	addsd	%xmm2, %xmm0		# xmm0 += product (use low 64 bits of ymm0)

	# Advance pointers
	leaq	8(%r13), %r13
	leaq	8(%r14), %r14
	decq	%r11
	cmpq	$0, %r11
	jg	.Lscalar_loop

.Lfinish:
	# Now ymm0 contains 4 partial sums. We need to sum them into a single double.
	# ymm0 = [s0, s1, s2, s3]
	# Sum: s0 + s1 + s2 + s3

	# Extract and sum
	vextractf128	$0, %ymm0, %xmm1	# xmm1 = [s1, s0] (low 128 bits of ymm0)
	vextractf128	$1, %ymm0, %xmm2	# xmm2 = [s3, s2] (high 128 bits of ymm0)

	# Sum s0 + s1: use haddpd
	vhaddpd	%xmm1, %xmm1, %xmm3	# xmm3 = [s0+s1, s0+s1]
	# Sum s2 + s3: use haddpd
	vhaddpd	%xmm2, %xmm2, %xmm4	# xmm4 = [s2+s3, s2+s3]

	# Now add the two results
	addsd	%xmm4, %xmm3		# xmm3 = (s0+s1) + (s2+s3)

	# Result is in xmm3 (low 64 bits). Move to xmm0 for return.
	movapd	%xmm3, %xmm0

	# Restore callee-saved registers
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx

	ret

	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
