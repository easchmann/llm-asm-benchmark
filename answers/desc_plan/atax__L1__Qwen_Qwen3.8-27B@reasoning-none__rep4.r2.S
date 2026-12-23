	.text
	.globl atax
	.type atax, @function
	.code64

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V AMD64 calling convention:
#   rdi  - m
#   rsi  - n
#   rdx  - A
#   rcx  - x
#   r8   - y
#   r9   - tmp
#
# Callee-saved registers: r12, r13, r14, r15, rbx, rbp
# Caller-saved registers can be used freely (rdi, rsi, rdx, rcx, r8, r9, r10, r11, rax)
# Floating point: xmm0-7, ymm0-15 (all caller-saved in AVX context for our purposes)

atax:
	# Prologue: save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11
	pushq	%rbp
	subq	$8, %rsp		# align to 32 bytes (after 7 pushes = 56 bytes, plus 8 = 64)

	# Save arguments to callee-saved / designated registers
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = x
	movq	%r8,  %rbx		# rbx = y
	movq	%r9,  %rcx		# rcx = tmp

	# ---- Step 1: Zero y[0..n-1] ----
	vxorpd	%ymm0, %ymm0, %ymm0		# ymm0 = 0.0

	movq	%r13, %rax
	shrq	$2, %rax				# rax = n / 4
	jz	.Lzero_y_tail

.Lzero_y_main:
	vmovupd	%ymm0, (%rbx)
	addq	$32, %rbx
	decq	%rax
	jnz	.Lzero_y_main

.Lzero_y_tail:
	movq	%r13, %rax
	andq	$3, %rax				# rax = n % 4
	jz	.Lzero_y_done

.Lzero_y_tail_loop:
	vmovq	%xmm0, (%rbx)
	addq	$8, %rbx
	decq	%rax
	jnz	.Lzero_y_tail_loop

.Lzero_y_done:

	# ---- Step 2: Outer loop over rows i = 0..m-1 ----
	# r12 = m (loop count)
	movq	$0, %rax				# rax = i

.Louter_check:
	cmpq	%r12, %rax
	je	.Louter_end

	# Compute row pointer: row = A + i * n * 8
	# Use r11 for row pointer
	movq	%rax, %r11
	imulq	%r13, %r11			# r11 = i * n
	leaq	(0, %r11, 8), %r11		# r11 = i * n * 8
	addq	%r14, %r11			# r11 = A + i*n*8 = row pointer

	# ---- Step 2a: Compute tmp[i] = dot product of A[i][*] and x[*] ----
	# We'll accumulate 4 partial sums in xmm0-xmm3, then reduce at the end.
	# Actually, a cleaner approach: use 4 separate 64-bit accumulators.
	# Let's use xmm0, xmm1, xmm2, xmm3 each holding one partial sum (64 bits each).
	# Initialize to zero.
	vxorpd	%xmm0, %xmm0, %xmm0		# acc0 = 0
	vxorpd	%xmm1, %xmm1, %xmm1		# acc1 = 0
	vxorpd	%xmm2, %xmm2, %xmm2		# acc2 = 0
	vxorpd	%xmm3, %xmm3, %xmm3		# acc3 = 0

	movq	%r11, %rdx			# rdx = current row pointer (points to A[i][0])
	movq	%r15, %r8			# r8 = x pointer

	# Vector dot product: process 4 doubles at a time
	movq	%r13, %rcx
	shrq	$2, %rcx				# rcx = n / 4
	jz	.Ldot_tail

.Ldot_main:
	vmovupd	(%rdx), %ymm4			# ymm4 = A[i][j..j+3]
	vmovupd	(%r8), %ymm5			# ymm5 = x[j..j+3]
	vmulpd	%ymm5, %ymm4, %ymm4		# ymm4 = product[i..i+3]

	# Extract the 4 products and add to respective accumulators
	# ymm4 contains [p0, p1, p2, p3] (lanes)
	# Use vextractf128 to split into two 128-bit halves
	vextractf128 $1, %ymm4, %xmm6		# xmm6 = [p2, p3]
	# xmm4 (low 128 of ymm4) = [p0, p1]

	# Extract p0 from xmm4 (low 64 bits)
	# Use vshufpd to permute: we want lane 0
	# Actually, simplest: use scalar adds with vmovsd-like extraction
	# p0 is in low 64 bits of xmm4
	vmovlpd	%xmm4, %xmm7			# xmm7 = [p0, p1] (low 128 of xmm4 which is [p0,p1])
	# Now xmm7 = [p0, p1]
	# To get p0 as scalar: use vextractf128? No, it's already in xmm7.
	# We can use vshufpd to duplicate or just add directly.
	# vaddsd only adds the low 64 bits.
	vaddsd	%xmm7, %xmm0, %xmm0		# acc0 += p0

	# p1 is in high 64 bits of xmm7
	# Permute xmm7 to get [p1, p0] or extract high 64
	vshufpd $1, %xmm7, %xmm7			# xmm7 = [p1, p0]
	vaddsd	%xmm7, %xmm1, %xmm1		# acc1 += p1

	# p2 is in low 64 bits of xmm6
	vmovlpd	%xmm6, %xmm7			# xmm7 = [p2, p3]
	vaddsd	%xmm7, %xmm2, %xmm2		# acc2 += p2

	# p3 is in high 64 bits of xmm7
	vshufpd $1, %xmm7, %xmm7			# xmm7 = [p3, p2]
	vaddsd	%xmm7, %xmm3, %xmm3		# acc3 += p3

	addq	$32, %rdx				# advance row pointer
	addq	$32, %r8				# advance x pointer
	decq	%rcx
	jnz	.Ldot_main

.Ldot_tail:
	# Handle remaining 1-3 elements
	movq	%r13, %rcx
	andq	$3, %rcx				# rcx = n % 4
	jz	.Ldot_done

.Ldot_tail_loop:
	vmovsd	(%rdx), %xmm4
	vmovsd	(%r8), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm4		# xmm4 = A[i][j] * x[j]
	vaddsd	%xmm4, %xmm0, %xmm0		# acc0 += product
	addq	$8, %rdx
	addq	$8, %r8
	decq	%rcx
	jnz	.Ldot_tail_loop

.Ldot_done:
	# Reduce acc0 + acc1 + acc2 + acc3 into a single scalar
	vaddsd	%xmm1, %xmm0, %xmm0		# acc0 = acc0 + acc1
	vaddsd	%xmm2, %xmm0, %xmm0		# acc0 = acc0 + acc2
	vaddsd	%xmm3, %xmm0, %xmm0		# acc0 = total sum (in low 64 bits)

	# Store tmp[i] = acc0
	# tmp + i * 8
	movq	%rax, %r11
	shlq	$3, %r11				# r11 = i * 8
	vmovsd	%xmm0, 8(%rcx, %r11)		# store to tmp[i]

	# ---- Step 2b: Update y[j] += A[i][j] * tmp[i] for j = 0..n-1 ----
	# Load tmp[i] into a register and broadcast
	vmovsd	8(%rcx, %r11), %xmm0		# xmm0 = tmp[i]
	vbroadcastsd %xmm0, %ymm0		# ymm0 = broadcast of tmp[i]

	# Reset pointers for the y update loop
	movq	%r11, %rdx			# rdx = row pointer (A[i][0])
	movq	%rbx, %r8			# r8 = y pointer

	movq	%r13, %rcx
	shrq	$2, %rcx				# rcx = n / 4
	jz	.Ly_update_tail

.Ly_update_main:
	vmovupd	(%rdx), %ymm1			# ymm1 = A[i][j..j+3]
	vmulpd	%ymm0, %ymm1, %ymm1		# ymm1 = A[i][j..j+3] * tmp[i]
	vmovupd	(%r8), %ymm2			# ymm2 = y[j..j+3]
	vaddpd	%ymm1, %ymm2, %ymm2		# ymm2 = y[j..j+3] + product
	vmovupd	%ymm2, (%r8)			# store back to y
	addq	$32, %rdx
	addq	$32, %r8
	decq	%rcx
	jnz	.Ly_update_main

.Ly_update_tail:
	movq	%r13, %rcx
	andq	$3, %rcx				# rcx = n % 4
	jz	.Ly_update_done

.Ly_update_tail_loop:
	vmovsd	(%rdx), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1		# xmm1 = A[i][j] * tmp[i]
	vaddsd	%xmm1, (%r8), %xmm1		# xmm1 = y[j] + product
	vmovsd	%xmm1, (%r8)			# store back to y
	addq	$8, %rdx
	addq	$8, %r8
	decq	%rcx
	jnz	.Ly_update_tail_loop

.Ly_update_done:

	# Increment outer loop counter
	incq	%rax
	jmp	.Louter_check

.Louter_end:

	# Epilogue: restore registers
	addq	$8, %rsp
	popq	%rbp
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size atax, .-atax
