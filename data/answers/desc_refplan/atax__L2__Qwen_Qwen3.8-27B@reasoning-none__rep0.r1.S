	.section .text
	.globl atax
	.type atax, @function
	.text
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
#
# Computes: y = A^T (A x)
# tmp holds the intermediate Ax (length m).
#
# All caller-saved registers are used. Stack is not touched.

atax:
	# Save arguments to scratch registers
	movq	%rdi, %r10		# r10 = m (row count)
	movq	%rsi, %r11		# r11 = n (column count)
	movq	%rdx, %r12		# r12 = A base
	movq	%rcx, %r13		# r13 = x base
	movq	%r8,  %r14		# r14 = y base
	movq	%r9,  %r15		# r15 = tmp base

	# Compute n & -4 (n rounded down to multiple of 4)
	movq	%r11, %r16
	andq	$-4, %r16		# r16 = n & -4 (vector part end)

	# 1. Clear y[0..n-1] to zero
	vxorpd	%ymm0, %ymm0, %ymm0		# ymm0 = 0

	# Vector clear: 4 doubles at a time
	movq	%r16, %rax		# rax = count of 4-element chunks? No, r16 is byte offset
	# Actually, let's count elements: n/4 chunks
	movq	%r11, %rax
	shrq	$2, %rax		# rax = n / 4
	movq	%r14, %rdi		# rdi = current y pointer

.Lclear_y_vec:
	testq	%rax, %rax
	jle	.Lclear_y_scalar_start
	vmovupd	%ymm0, (%rdi)		# store 4 zeros
	addq	$32, %rdi
	decq	%rax
	jmp	.Lclear_y_vec

.Lclear_y_scalar_start:
	# Scalar clear for remainder
	movq	%r11, %rax
	andq	$3, %rax		# rax = n mod 4
	testq	%rax, %rax
	jle	.Lclear_y_done

.Lclear_y_scalar_loop:
	vmovsd	%xmm0, (%rdi)		# store one zero double
	addq	$8, %rdi
	decq	%rax
	jne	.Lclear_y_scalar_loop
.Lclear_y_done:

	# Reset y base pointer
	movq	%r14, %rdi		# rdi = y base

	# 2. Main row loop
	# r10 = m (remaining rows)
	# r12 = A base, we'll advance it
	# r15 = tmp base, we'll advance it

	testq	%r10, %r10
	jle	.Ldone

.Lrow_loop:
	# Current row pointer: r12
	# Compute dot product s = sum(A_row[j] * x[j]) for j=0..n-1
	# Use ymm1 as vector accumulator for 4 partial sums

	vxorpd	%ymm1, %ymm1, %ymm1		# ymm1 = 0 (vector accumulator)

	movq	%r12, %rax		# rax = A row pointer
	movq	%r13, %rbx		# rbx = x pointer
	movq	%r11, %rcx		# rcx = n

	# Vector dot product part: j < n & -4, step 4
	movq	%r16, %rdx		# rdx = n & -4 (vector part count in elements)
	shrq	$2, %rdx		# rdx = number of 4-element groups
	movq	%rax, %r8		# r8 = A row current
	movq	%rbx, %r9		# r9 = x current

.Ldot_vec:
	testq	%rdx, %rdx
	jle	.Ldot_scalar_start
	vmovupd	(%r8), %ymm2		# load 4 A values
	vmovupd	(%r9), %ymm3		# load 4 x values
	vmulpd	%ymm3, %ymm2, %ymm2	# ymm2 = A*x
	vaddpd	%ymm2, %ymm1, %ymm1	# ymm1 += A*x
	addq	$32, %r8
	addq	$32, %r9
	decq	%rdx
	jmp	.Ldot_vec

.Ldot_scalar_start:
	# Scalar dot product for remainder
	movq	%r11, %rax
	andq	$3, %rax		# rax = n mod 4
	movq	%r12, %rbx		# rbx = A row start (we need to recompute or track)
	# Actually, r8 is at end of vector part. Let's use r8 for scalar part start
	# r8 was advanced to end of vector part. So r8 is correct start for scalar.
	# But we need x pointer too. r9 is at end of vector part.
	# So r8 and r9 are at the correct positions for scalar part.
	testq	%rax, %rax
	jle	.Ldot_reduce

.Ldot_scalar_loop:
	vmovsd	(%r8), %xmm4		# load A[j]
	vmovsd	(%r9), %xmm5		# load x[j]
	vmulsd	%xmm5, %xmm4, %xmm4	# xmm4 = A[j]*x[j]
	vaddsd	%xmm4, %xmm1, %xmm1	# xmm1 (lower) += product
	addq	$8, %r8
	addq	$8, %r9
	decq	%rax
	jne	.Ldot_scalar_loop

.Ldot_reduce:
	# Reduce ymm1 (4 lanes) to scalar
	# ymm1 = [s0, s1, s2, s3]
	# We want s0+s1+s2+s3

	# Extract upper 128 bits to xmm2
	vextractf128 $1, %ymm1, %xmm2	# xmm2 = [s2, s3]
	# Lower 128 is already in xmm1
	vaddpd	%xmm2, %xmm1, %xmm1	# xmm1 = [s0+s2, s1+s3]

	# Now sum the two doubles in xmm1
	# Shuffle to swap, then add
	vshufpd	$1, %xmm1, %xmm1, %xmm2	# xmm2 = [s1+s3, s0+s2]
	vaddpd	%xmm2, %xmm1, %xmm1	# xmm1 = [sum, ...]

	# Now xmm1 lower double = total sum s
	# Store s to tmp
	movq	%r15, %rax		# rax = tmp current
	vmovsd	%xmm1, (%rax)		# tmp[i] = s

	# Update y[j] += A[i][j] * s for all j
	# Broadcast s to ymm4
	vbroadcastsd	%xmm1, %ymm4	# ymm4 = [s, s, s, s]

	# Need to iterate over A row again and y
	# r12 = A row start, r14 = y base
	movq	%r12, %r8		# r8 = A row pointer
	movq	%r14, %r9		# r9 = y pointer
	movq	%r11, %rax		# rax = n

	# Vector update part
	movq	%r16, %rdx		# rdx = n & -4
	shrq	$2, %rdx		# rdx = number of 4-element groups

.Lupdate_y_vec:
	testq	%rdx, %rdx
	jle	.Lupdate_y_scalar_start
	vmovupd	(%r8), %ymm2		# load 4 A values
	vmulpd	%ymm4, %ymm2, %ymm2	# ymm2 = A * s
	vmovupd	(%r9), %ymm3		# load 4 y values
	vaddpd	%ymm2, %ymm3, %ymm3	# ymm3 = y + A*s
	vmovupd	%ymm3, (%r9)		# store back to y
	addq	$32, %r8
	addq	$32, %r9
	decq	%rdx
	jmp	.Lupdate_y_vec

.Lupdate_y_scalar_start:
	# Scalar update for remainder
	movq	%r11, %rax
	andq	$3, %rax		# rax = n mod 4
	testq	%rax, %rax
	jle	.Ladvance_row

.Lupdate_y_scalar_loop:
	vmovsd	(%r8), %xmm5		# load A[j]
	vmulsd	%xmm1, %xmm5, %xmm5	# xmm5 = A[j] * s
	vmovsd	(%r9), %xmm6		# load y[j]
	vaddsd	%xmm5, %xmm6, %xmm6	# xmm6 = y[j] + A[j]*s
	vmovsd	%xmm6, (%r9)		# store back to y
	addq	$8, %r8
	addq	$8, %r9
	decq	%rax
	jne	.Lupdate_y_scalar_loop

.Ladvance_row:
	# Advance pointers for next row
	movq	%r11, %rax
	shlq	$3, %rax		# rax = n * 8
	addq	%rax, %r12		# r12 = next A row
	addq	$8, %r15		# r15 = next tmp element

	decq	%r10		# m--
	jne	.Lrow_loop

.Ldone:
	vzeroupper
	ret

	.size atax, .-atax
	.ident "GCC: (Ubuntu) 9.2.1"
	.section .note.GNU-stack,"",@progbits
