	.text
	.globl	prefix_sum
	.type	prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   %rdi = n, %rsi = a, %rdx = out      (System V AMD64)
# Leaf function; only caller-saved registers are used.

prefix_sum:
	movq	%rdi, %rcx
	shrq	$2, %rcx			# %rcx = n / 4 (full 4-element blocks)
	andl	$3, %edi			# %rdi = n % 4 (scalar tail count)

	vpxor	%ymm1, %ymm1, %ymm1		# %ymm1 = broadcast carry-in, starts at 0
	vpxor	%ymm4, %ymm4, %ymm4		# %ymm4 = zero, used to clear lanes in blends

	testq	%rcx, %rcx
	jz	.Ltail_setup			# n < 4: straight to scalar tail

	.p2align	4
.Lvec_loop:
	vmovdqu	(%rsi), %ymm0			# %ymm0 = [x0, x1, x2, x3]

	# In-block inclusive scan, round 1: add lanes shifted left by 1
	vpermq	$0x93, %ymm0, %ymm2		# %ymm2 = [x3, x0, x1, x2]
	vpblendd $0xFC, %ymm2, %ymm4, %ymm2	# %ymm2 = [0, x0, x1, x2]
	vpaddq	%ymm2, %ymm0, %ymm0		# %ymm0 = [x0, x0+x1, x1+x2, x2+x3]

	# Round 2: add lanes shifted left by 2
	vpermq	$0x4E, %ymm0, %ymm2		# %ymm2 = [y2, y3, y0, y1]
	vpblendd $0xF0, %ymm2, %ymm4, %ymm2	# %ymm2 = [0, 0, y0, y1]
	vpaddq	%ymm2, %ymm0, %ymm0		# %ymm0 = in-block inclusive scan

	# Add carry from all previous blocks, store, then update carry
	vpaddq	%ymm1, %ymm0, %ymm0		# %ymm0 = out[i .. i+3]
	vmovdqu	%ymm0, (%rdx)
	vpermq	$0xFF, %ymm0, %ymm1		# new carry = broadcast lane 3

	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jnz	.Lvec_loop

.Ltail_setup:
	vmovq	%xmm1, %r8			# scalar carry (all lanes of %ymm1 equal)
	testq	%rdi, %rdi
	jz	.Ldone				# n a multiple of 4: nothing left

	.p2align	4
.Ltail_loop:
	movq	(%rsi), %rax
	addq	%r8, %rax			# running total + a[j]
	movq	%rax, (%rdx)
	movq	%rax, %r8			# carry forward for next element
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Ltail_loop

.Ldone:
	vzeroupper
	ret

	.size	prefix_sum, .-prefix_sum
	.section .note.GNU-stack,"",@progbits
