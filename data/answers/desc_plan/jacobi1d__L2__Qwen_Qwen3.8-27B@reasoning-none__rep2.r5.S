	.file	"jacobi1d.s"
	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

	.section .rodata
	.align 8
.LC_1_3:
	.quad	0x3FC5555555555555

	.text

jacobi1d:
	# Prologue
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp
	subq	$16, %rsp

	# Save arguments
	movq	%rdi, %r13	# tsteps
	movq	%rsi, %r12	# n
	movq	%rdx, %r14	# A pointer
	movq	%rcx, %r15	# B pointer

	# m = n - 2 (number of interior elements)
	leaq	-2(%r12), %r8
	cmpq	$0, %r8
	jle	.L_done	# m <= 0, nothing to do (but n>=3 so m>=1)

	# Point to first interior element: A[1] and B[1]
	addq	$8, %r14	# r14 -> A[1]
	addq	$8, %r15	# r15 -> B[1]

.L_outer_loop:
	cmpq	$0, %r13
	je	.L_done

	# Load 1/3 into ymm3 for vector use
	vmovapd	.LC_1_3(%rip), %xmm3
	vmovddup	%xmm3, %xmm3
	vmovq	%xmm3, %xmm0
	vpunpcklpd	%xmm0, %xmm3, %xmm3
	vinsertf128	$1, %xmm3, %ymm3, %ymm3

	# ---- Half-step 1: A -> B ----
	movq	%r14, %r9		# r9 = src (A), points to A[1]
	movq	%r15, %r10		# r10 = dst (B), points to B[1]
	movq	%r8, %r11		# r11 = m (total interior elements)

	# Vector part: process 4 elements at a time
	movq	%r11, %r16
	andq	$~3, %r16		# r16 = m & ~3 (number of elements to process with vector)
	cmpq	$0, %r16
	je	.L_skip_vec1
.L_vec_loop1:
	# r9 points to src[j], where j is the interior index (0-based)
	# We need to load:
	#   left: src[j-1] .. src[j+2]  -> 4 elements
	#   mid:  src[j] .. src[j+3]    -> 4 elements
	#   right: src[j+1] .. src[j+4] -> 4 elements
	vmovupd	-8(%r9), %ymm0
	vmovupd	(%r9), %ymm1
	vmovupd	8(%r9), %ymm2

	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vmulpd	%ymm3, %ymm0, %ymm0

	vmovupd	%ymm0, (%r10)

	addq	$32, %r9
	addq	$32, %r10
	subq	$4, %r16
	cmpq	$0, %r16
	jne	.L_vec_loop1
.L_skip_vec1:

	# Scalar tail for remaining elements (m % 4)
	movq	%r11, %r16
	andq	$3, %r16		# r16 = m & 3 (number of remaining elements)
	cmpq	$0, %r16
	je	.L_after_scalar1
.L_scalar_loop1:
	# Compute B[j] = (A[j-1] + A[j] + A[j+1]) / 3
	# r9 points to A[j], r10 points to B[j]
	movsd	-8(%r9), %xmm0
	addsd	(%r9), %xmm0
	addsd	8(%r9), %xmm0
	mulsd	%xmm3, %xmm0
	movsd	%xmm0, (%r10)
	addq	$8, %r9
	addq	$8, %r10
	decq	%r16
	jne	.L_scalar_loop1
.L_after_scalar1:

	# ---- Half-step 2: B -> A ----
	movq	%r15, %r9		# r9 = src (B), points to B[1]
	movq	%r14, %r10		# r10 = dst (A), points to A[1]
	movq	%r8, %r11		# r11 = m

	# Vector part
	movq	%r11, %r16
	andq	$~3, %r16		# r16 = m & ~3
	cmpq	$0, %r16
	je	.L_skip_vec2
.L_vec_loop2:
	vmovupd	-8(%r9), %ymm0
	vmovupd	(%r9), %ymm1
	vmovupd	8(%r9), %ymm2

	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vmulpd	%ymm3, %ymm0, %ymm0

	vmovupd	%ymm0, (%r10)

	addq	$32, %r9
	addq	$32, %r10
	subq	$4, %r16
	cmpq	$0, %r16
	jne	.L_vec_loop2
.L_skip_vec2:

	# Scalar tail
	movq	%r11, %r16
	andq	$3, %r16		# r16 = m & 3
	cmpq	$0, %r16
	je	.L_after_scalar2
.L_scalar_loop2:
	movsd	-8(%r9), %xmm0
	addsd	(%r9), %xmm0
	addsd	8(%r9), %xmm0
	mulsd	%xmm3, %xmm0
	movsd	%xmm0, (%r10)
	addq	$8, %r9
	addq	$8, %r10
	decq	%r16
	jne	.L_scalar_loop2
.L_after_scalar2:

	# End of one outer iteration
	decq	%r13
	cmpq	$0, %r13
	jne	.L_outer_loop

.L_done:
	vzeroupper
	addq	$16, %rsp
	popq	%rbp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	jacobi1d, .-jacobi1d
	.section .note.GNU-stack,"",@progbits
