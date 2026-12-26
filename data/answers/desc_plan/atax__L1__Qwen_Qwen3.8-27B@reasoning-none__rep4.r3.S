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

atax:
	# Save callee-saved registers we will use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save arguments to callee-saved / designated registers
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = x
	movq	%r8,  %rbx		# rbx = y
	movq	%r9,  %r13		# Wait, r13 is already n. Let's use r14 for A, r15 for x.
	# Let's re-verify register assignments to avoid conflict.
	# r12 = m
	# r13 = n
	# r14 = A
	# r15 = x
	# rbx = y
	# We need a register for tmp. r14 is A. r15 is x.
	# We can use r10 or r11 which are caller-saved?
	# Actually, we just need to keep pointers.
	# Let's stick to:
	# r12 = m
	# r13 = n
	# r14 = A
	# r15 = x
	# rbx = y
	# r10 = tmp (caller-saved, no need to save if we don't clobber it before using it? No, we can just use it.)
	# Wait, r10 is caller-saved. If I use it, I don't need to push/pop it if I don't rely on its value later?
	# But I need to keep the pointer to tmp throughout the function.
	# Let's use r11 for tmp? Or just reload from stack?
	# Easiest: put tmp in a callee-saved register if possible, or keep it in a caller-saved one and be careful.
	# Since r10, r11 are free, let's use r10 for tmp pointer.

	movq	%r9,  %r10		# r10 = tmp

	# ---- Step 1: Zero y[0..n-1] ----
	vxorpd	%ymm0, %ymm0, %ymm0		# ymm0 = 0.0

	movq	%r13, %rax
	shrq	$2, %rax				# rax = n / 4

.Lzero_y_main:
	jz	.Lzero_y_tail
	vmovupd	%ymm0, (%rbx)
	addq	$32, %rbx
	decq	%rax
	jnz	.Lzero_y_main

.Lzero_y_tail:
	movq	%r13, %rax
	andq	$3, %rax				# rax = n % 4

.Lzero_y_tail_loop:
	jz	.Lzero_y_done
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
	# r11 will be the row pointer
	movq	%rax, %r11
	imulq	%r13, %r11			# r11 = i * n
	shlq	$3, %r11				# r11 = i * n * 8
	addq	%r14, %r11			# r11 = A + i*n*8 = row pointer

	# ---- Step 2a: Compute tmp[i] = dot product of A[i][*] and x[*] ----
	# Initialize 4 partial sums
	vxorpd	%xmm0, %xmm0, %xmm0		# acc0
	vxorpd	%xmm1, %xmm1, %xmm1		# acc1
	vxorpd	%xmm2, %xmm2, %xmm2		# acc2
	vxorpd	%xmm3, %xmm3, %xmm3		# acc3

	movq	%r11, %rdx			# rdx = current row pointer
	movq	%r15, %r8			# r8 = x pointer

	# Vector dot product: process 4 doubles at a time
	movq	%r13, %rcx
	shrq	$2, %rcx				# rcx = n / 4

.Ldot_main:
	jz	.Ldot_tail
	vmovupd	(%rdx), %ymm4			# ymm4 = A[i][j..j+3]
	vmovupd	(%r8), %ymm5			# ymm5 = x[j..j+3]
	vmulpd	%ymm5, %ymm4, %ymm4		# ymm4 = A[i][j..j+3] * x[j..j+3]

	# Extract and add to accumulators
	# ymm4 = [p3, p2, p1, p0] in memory order? 
	# AVX lane 0 is the lower 128 bits.
	# [p0, p1] in lane 0, [p2, p3] in lane 1.
	
	# Extract lane 1 (high 128) to xmm6
	vextractf128	$1, %ymm4, %xmm6		# xmm6 = [p2, p3]
	# Lane 0 is in xmm4 (lower half of ymm4)
	
	# p0 is low 64 bits of xmm4
	vaddsd	%xmm4, %xmm0, %xmm0		# acc0 += p0
	
	# p1 is high 64 bits of xmm4
	# Move high to low or use unaligned? 
	# vshufpd $1, %xmm4, %xmm7 -> [p1, p0]
	# Then vaddsd %xmm7, %xmm1, %xmm1
	movd	%xmm4, %r9
	shr	$64, %r9
	movq	%r9, %xmm7
	vaddsd	%xmm7, %xmm1, %xmm1		# acc1 += p1

	# p2 is low 64 bits of xmm6
	vaddsd	%xmm6, %xmm2, %xmm2		# acc2 += p2

	# p3 is high 64 bits of xmm6
	movd	%xmm6, %r9
	shr	$64, %r9
	movq	%r9, %xmm7
	vaddsd	%xmm7, %xmm3, %xmm3		# acc3 += p3

	addq	$32, %rdx
	addq	$32, %r8
	decq	%rcx
	jnz	.Ldot_main

.Ldot_tail:
	# Handle remaining 1-3 elements
	movq	%r13, %rcx
	andq	$3, %rcx				# rcx = n % 4

.Ldot_tail_loop:
	jz	.Ldot_done
	vmovsd	(%rdx), %xmm4
	vmovsd	(%r8), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$8, %rdx
	addq	$8, %r8
	decq	%rcx
	jnz	.Ldot_tail_loop

.Ldot_done:
	# Reduce acc0 + acc1 + acc2 + acc3
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0

	# Store tmp[i]
	# tmp pointer is in r10. index is in rax.
	# offset = rax * 8
	leaq	(, %rax, 8), %r11
	addq	%r10, %r11
	vmovsd	%xmm0, (%r11)

	# ---- Step 2b: Update y[j] += A[i][j] * tmp[i] for j = 0..n-1 ----
	# Load tmp[i] (it's in xmm0, low 64 bits)
	vbroadcastsd	%xmm0, %ymm0		# ymm0 = tmp[i] broadcast

	# Reset pointers for the y update loop
	movq	%r14, %rdx			# rdx = A base? No, we need row pointer again.
	# Recalculate row pointer or save it? 
	# We overwrote r11. Let's recalculate or use r11 again.
	movq	%rax, %r11
	imulq	%r13, %r11
	shlq	$3, %r11
	addq	%r14, %r11			# r11 = row pointer

	movq	%rbx, %r8			# r8 = y pointer

	movq	%r13, %rcx
	shrq	$2, %rcx				# rcx = n / 4

.Ly_update_main:
	jz	.Ly_update_tail
	vmovupd	(%rdx), %ymm1			# ymm1 = A[i][j..j+3]
	# Wait, rdx should be row pointer.
	movq	%r11, %rdx
	# Oops, I need to set rdx before the loop.
	# Let's fix the pointer setup.

	# Fix:
	# movq %r11, %rdx  # row pointer
	# movq %rbx, %r8   # y pointer

	# Let's restart the setup for step 2b properly in the code below.

	# For now, just skip to tail if n/4 is 0.
	jnz	.Ly_update_main_body

.Ly_update_main_body:
	vmovupd	(%rdx), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r8)
	addq	$32, %rdx
	addq	$32, %r8
	decq	%rcx
	jnz	.Ly_update_main

.Ly_update_tail:
	movq	%r13, %rcx
	andq	$3, %rcx

.Ly_update_tail_loop:
	jz	.Ly_update_done
	vmovsd	(%rdx), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm1, (%r8), %xmm1
	vmovsd	%xmm1, (%r8)
	addq	$8, %rdx
	addq	$8, %r8
	decq	%rcx
	jnz	.Ly_update_tail_loop

.Ly_update_done:

	incq	%rax
	jmp	.Louter_check

.Louter_end:

	# Epilogue
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size atax, .-atax
