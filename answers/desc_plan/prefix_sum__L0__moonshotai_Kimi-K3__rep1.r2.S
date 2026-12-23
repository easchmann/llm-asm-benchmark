	.text
	.globl	prefix_sum
	.type	prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out
prefix_sum:
	movq	%rdi, %rcx
	shrq	$2, %rcx		# rcx = n / 4  (number of 4-element blocks)
	movq	%rdi, %r8
	andq	$3, %r8			# r8  = n % 4  (tail elements)

	vpxor	%ymm2, %ymm2, %ymm2	# zero vector (blend source)
	vpxor	%ymm3, %ymm3, %ymm3	# running sum s = 0, broadcast in all lanes

	testq	%rcx, %rcx
	jz	.Ltail_setup		# fewer than 4 elements: skip vector loop

.Lloop:					# 4 longs per iteration
	vmovdqu	(%rsi), %ymm0		# ymm0 = [a0, a1, a2, a3]
	vpslldq	$8, %ymm0, %ymm1	# ymm1 = [0, a0, 0, a2]
	vpaddq	%ymm1, %ymm0, %ymm0	# ymm0 = [a0, a0+a1, a2, a2+a3]
	vpermq	$0x50, %ymm0, %ymm1	# ymm1 = [a0, a0, a0+a1, a0+a1]
	vpblendd $0xF0, %ymm1, %ymm2, %ymm1
					# ymm1 = [0, 0, a0+a1, a0+a1]
					# AT&T: vpblendd $imm, src2, src1, dst
					# selects from src2 (ymm1) where imm bit = 1
	vpaddq	%ymm1, %ymm0, %ymm0	# block-local inclusive scan
	vpaddq	%ymm3, %ymm0, %ymm0	# add incoming running sum
	vmovdqu	%ymm0, (%rdx)		# store out[i..i+3]
	vpermq	$0xFF, %ymm0, %ymm3	# new running sum: broadcast lane 3

	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jnz	.Lloop

.Ltail_setup:
	vmovq	%xmm3, %rax		# rax = current running sum s (lane 0)
	testq	%r8, %r8
	jz	.Ldone

.Ltail:					# n % 4 remaining elements
	addq	(%rsi), %rax		# s += a[i]
	movq	%rax, (%rdx)		# out[i] = s
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%r8
	jnz	.Ltail

.Ldone:
	vzeroupper
	ret

	.size	prefix_sum, .-prefix_sum

	.section .note.GNU-stack,"",@progbits
