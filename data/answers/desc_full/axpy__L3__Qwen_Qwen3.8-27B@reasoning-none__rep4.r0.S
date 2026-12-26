# axpy: void axpy(long n, double a, const double *x, double *y)
# x86-64 Linux System V calling convention
# %rdi = n
# %rsi = a
# %rdx = x
# %rcx = y

	.text
	.globl axpy
	.type axpy, @function

axpy:
	# Save callee-saved registers we will use: %rbx, %r12, %r13, %r14, %r15
	# Also save XMM/YMM registers we use.
	# We'll use AVX2 with 4-wide unroll (32 bytes = 4 doubles per YMM register).

	# First, check if n is small (<= 8) and handle with scalar/128-bit
	# Otherwise, use AVX2 256-bit operations.

	# Let's use a strategy:
	# - If n < 8, do element by element or with 128-bit SSE
	# - Else, process 4 doubles at a time with AVX2, then handle remainder

	# Save registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Load arguments
	movq	%rdi, %r12		# r12 = n
	movsd	%rsi, %xmm0		# xmm0 = a
	# Broadcast a into all 4 lanes
	vbroadcasterpd %xmm0, %ymm0	# ymm0 = [a, a, a, a]

	movq	%rdx, %r13		# r13 = x
	movq	%rcx, %r14		# r14 = y

	# If n < 8, handle with scalar loop
	cmpq	$8, %r12
	jb	.Lsmall_n

	# Large n case: process 4 doubles at a time
	# Align? We'll just process without alignment for simplicity,
	# but we need to handle unaligned loads. Actually, let's just
	# do it simply: process min(n, 4) aligned part if needed.
	
	# For simplicity, we'll process in chunks of 4, handling the
	# unaligned start by processing one at a time until aligned,
	# or just use unaligned loads which work fine on modern CPUs.
	
	# Let's just process 4 at a time, and handle remainder.
	
	# Compute how many groups of 4 we can do
	movq	%r12, %rbx
	shr	%rbx, 2		# rbx = n / 4

	# Process rbx groups of 4
	movq	%rbx, %r15
	jz	.Ldone_avx2_loop

.Lavx2_loop:
	vmovupd	0(%r13), %ymm1	# ymm1 = x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1	# ymm1 = a * x[i..i+3]
	vaddpd	0(%r14), %ymm1, %ymm1	# ymm1 = y[i..i+3] + a*x[i..i+3]
	vmovupd	%ymm1, 0(%r14)		# store back
	addq	$32, %r13		# x += 4 doubles = 32 bytes
	addq	$32, %r14		# y += 4 doubles = 32 bytes
	decq	%r15
	jnz	.Lavx2_loop

.Ldone_avx2_loop:
	# Now handle remainder: r12 - 4*rbx elements remain
	movq	%r12, %rbx
	shl	%rbx, 2
	subq	%rbx, %r12		# r12 = remainder (0, 1, 2, or 3)
	cmpq	$0, %r12
	je	.Ldone

	# Handle remainder with scalar
.Lremainder_loop:
	movsd	0(%r13), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	0(%r14), %xmm1
	movsd	%xmm1, 0(%r14)
	addq	$8, %r13
	addq	$8, %r14
	decq	%r12
	jnz	.Lremainder_loop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

.Lsmall_n:
	# n < 8, process element by element
	movq	%r12, %r15
	jz	.Ldone_small

.Lsmall_loop:
	movsd	0(%r13), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	0(%r14), %xmm1
	movsd	%xmm1, 0(%r14)
	addq	$8, %r13
	addq	$8, %r14
	decq	%r15
	jnz	.Lsmall_loop

.Ldone_small:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size axpy, .-axpy
