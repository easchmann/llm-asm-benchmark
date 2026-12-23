	.section .text
	.globl atax
	.type atax, @function
	.align 16

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V ABI:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = x
#   r8  = y
#   r9  = tmp

atax:
	# Save arguments
	movq	%rdi, %r10		# m
	movq	%rsi, %r11		# n
	movq	%rdx, %r12		# A
	movq	%rcx, %r13		# x
	movq	%r8,  %r14		# y
	movq	%r9,  %r15		# tmp

	# n & -4
	movq	%r11, %r16
	andq	$-4, %r16		# r16 = n & -4

	# Clear y to zero
	vxorpd	%ymm0, %ymm0, %ymm0

	# Vector clear
	movq	%r11, %rax
	shrq	$2, %rax		# number of 4-element groups
	movq	%r14, %rdi

.Lclear_y_vec:
	testq	%rax, %rax
	jle	.Lclear_y_scalar_start
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	decq	%rax
	jmp	.Lclear_y_vec

.Lclear_y_scalar_start:
	movq	%r11, %rax
	andq	$3, %rax
	testq	%rax, %rax
	jle	.Lclear_y_done

.Lclear_y_scalar_loop:
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rax
	jne	.Lclear_y_scalar_loop
.Lclear_y_done:

	# Reset pointers for main loop
	movq	%r14, %rdi		# y base

	testq	%r10, %r10
	jle	.Ldone

.Lrow_loop:
	# Compute dot product s = sum(A_row[j] * x[j])
	vxorpd	%ymm1, %ymm1, %ymm1

	movq	%r12, %r8		# A row pointer
	movq	%r13, %r9		# x pointer
	movq	%r11, %rax		# n

	# Vector dot product
	movq	%r16, %rdx
	shrq	$2, %rdx

.Ldot_vec:
	testq	%rdx, %rdx
	jle	.Ldot_scalar_start
	vmovupd	(%r8), %ymm2
	vmovupd	(%r9), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	addq	$32, %r8
	addq	$32, %r9
	decq	%rdx
	jmp	.Ldot_vec

.Ldot_scalar_start:
	movq	%r11, %rax
	andq	$3, %rax
	testq	%rax, %rax
	jle	.Ldot_reduce

.Ldot_scalar_loop:
	vmovsd	(%r8), %xmm4
	vmovsd	(%r9), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm1, %xmm1
	addq	$8, %r8
	addq	$8, %r9
	decq	%rax
	jne	.Ldot_scalar_loop

.Ldot_reduce:
	# Reduce ymm1 to scalar
	vextractf128 $1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vshufpd	$1, %xmm1, %xmm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1

	# Store s to tmp
	vmovsd	%xmm1, (%r15)

	# Broadcast s
	vbroadcastsd	%xmm1, %ymm4

	# Update y[j] += A[i][j] * s
	movq	%r12, %r8		# A row pointer
	movq	%r14, %r9		# y pointer
	movq	%r16, %rdx
	shrq	$2, %rdx

.Lupdate_y_vec:
	testq	%rdx, %rdx
	jle	.Lupdate_y_scalar_start
	vmovupd	(%r8), %ymm2
	vmulpd	%ymm4, %ymm2, %ymm2
	vmovupd	(%r9), %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r9)
	addq	$32, %r8
	addq	$32, %r9
	decq	%rdx
	jmp	.Lupdate_y_vec

.Lupdate_y_scalar_start:
	movq	%r11, %rax
	andq	$3, %rax
	testq	%rax, %rax
	jle	.Ladvance_row

.Lupdate_y_scalar_loop:
	vmovsd	(%r8), %xmm5
	vmulsd	%xmm1, %xmm5, %xmm5
	vmovsd	(%r9), %xmm6
	vaddsd	%xmm5, %xmm6, %xmm6
	vmovsd	%xmm6, (%r9)
	addq	$8, %r8
	addq	$8, %r9
	decq	%rax
	jne	.Lupdate_y_scalar_loop

.Ladvance_row:
	# Advance to next row
	movq	%r11, %rax
	shlq	$3, %rax
	addq	%rax, %r12		# A += n*8
	addq	$8, %r15		# tmp += 8

	decq	%r10
	jne	.Lrow_loop

.Ldone:
	vzeroupper
	ret

	.size atax, .-atax
	.section .note.GNU-stack,"",@progbits
