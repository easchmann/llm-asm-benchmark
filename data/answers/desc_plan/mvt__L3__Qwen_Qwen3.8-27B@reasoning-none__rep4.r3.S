	.text
	.globl mvt
	.type mvt, @function
	.p2align 4

mvt:
	# System V AMD64 ABI arguments:
	# rdi: n
	# rsi: x1
	# rdx: x2
	# rcx: y_1
	# r8:  y_2
	# r9:  A

	# Save callee-saved registers we'll use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Store base pointers in callee-saved registers
	movq	%rsi, %r13		# x1
	movq	%rdx, %r14		# x2
	movq	%rcx, %r12		# y_1
	movq	%r8,  %r15		# y_2

	# If n == 0, nothing to do
	testq	%rdi, %rdi
	je	.Ldone

	# ============================================================
	# Phase 1: x1[i] += dot(A_row_i, y_1)
	# For each i from 0 to n-1:
	#   sum = 0
	#   for j from 0 to n-1:
	#     sum += A[i*n + j] * y_1[j]
	#   x1[i] += sum
	# ============================================================

	# i from 0 to n-1
	xorl	%eax, %eax		# i = 0

.Lp1:
	cmpq	%rdi, %rax
	jge	.Lp1_done

	# Compute A row i start: r10 = i * n
	movq	%rax, %r10
	imulq	%rdi, %r10		# r10 = i * n (element index)

	# Pointers:
	# rsi = A + i*n*8 (start of row i)
	# rcx = y_1
	# r11 = vector iterations count = n / 4

	leaq	(%r9, %r10, 8), %rsi	# rsi = A + i*n*8
	movq	%r12, %rcx		# rcx = y_1
	movq	%rdi, %r11		# r11 = n
	shrq	$2, %r11		# r11 = n / 4

	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator for vector sum

	# Vector loop: process 4 doubles at a time
.Lp1_vec:
	testq	%r11, %r11
	jz	.Lp1_scalar_part

	vmovupd	(%rsi), %ymm1
	vmovupd	(%rcx), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rsi
	addq	$32, %rcx
	decq	%r11
	jmp	.Lp1_vec

.Lp1_scalar_part:
	# Handle remainder: n % 4 elements
	movq	%rdi, %r11		# r11 = n
	andq	$3, %r11		# r11 = n % 4

.Lp1_scalar:
	testq	%r11, %r11
	jz	.Lp1_acc_done

	movsd	(%rsi), %xmm1
	movsd	(%rcx), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0	# accumulate into lower 64 bits of ymm0
	addq	$8, %rsi
	addq	$8, %rcx
	decq	%r11
	jmp	.Lp1_scalar

.Lp1_acc_done:
	# Horizontal sum of ymm0 to get scalar sum
	# ymm0 has 4 doubles: [d0, d1, d2, d3]
	# We need d0 + d1 + d2 + d3

	# Extract upper 128 bits
	vextractf128	$1, %ymm0, %xmm1
	# xmm1 = [d2, d3], xmm0 = [d0, d1]
	vaddpd	%xmm1, %xmm0, %xmm0
	# xmm0 = [d0+d2, d1+d3]
	# Now add the two elements
	movhlps	%xmm0, %xmm1	# xmm1 = [d1+d3, d1+d3]
	addsd	%xmm1, %xmm0	# xmm0 = (d0+d2) + (d1+d3)

	# Add to x1[i]
	# x1[i] is at r13 + i*8
	leaq	(%r13, %rax, 8), %rsi
	addsd	(%rsi), %xmm0
	movsd	%xmm0, (%rsi)

	# Increment i
	incq	%rax
	jmp	.Lp1

.Lp1_done:
	# ============================================================
	# Phase 2: x2[i] += dot(A_col_i, y_2)
	# For each i from 0 to n-1:
	#   sum = 0
	#   for j from 0 to n-1:
	#     sum += A[j*n + i] * y_2[j]
	#   x2[i] += sum
	# Scalar inner loop
	# ============================================================

	xorl	%eax, %eax		# i = 0

.Lp2:
	cmpq	%rdi, %rax
	jge	.Lp2_done

	# sum2 = 0
	vxorps	%xmm0, %xmm0, %xmm0	# use xmm0 as scalar accumulator

	# A_col_i: elements at A[j*n + i] for j=0..n-1
	# Start at A + i, stride n*8
	# y_2: elements at y_2 + j*8

	# Set up pointers
	# rsi = A + i*8
	# rcx = y_2
	# rdx = n (inner loop count)
	# r11 = n * 8 (stride)

	leaq	(%r9, %rax, 8), %rsi	# rsi = A + i*8
	movq	%r15, %rcx		# rcx = y_2
	movq	%rdi, %rdx		# rdx = n
	movq	%rdi, %r11
	salq	$3, %r11		# r11 = n * 8

.Lp2_inner:
	testq	%rdx, %rdx
	jz	.Lp2_acc_done

	movsd	(%rsi), %xmm1
	movsd	(%rcx), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	addq	%r11, %rsi		# rsi += n*8
	addq	$8, %rcx		# rcx += 8
	decq	%rdx
	jmp	.Lp2_inner

.Lp2_acc_done:
	# Add to x2[i]
	leaq	(%r14, %rax, 8), %rsi
	addsd	(%rsi), %xmm0
	movsd	%xmm0, (%rsi)

	incq	%rax
	jmp	.Lp2

.Lp2_done:
.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size mvt, .-mvt
