	.text
	.p2align 4
	.globl	prefix_sum
	.type	prefix_sum, @function

prefix_sum:
	# rdi = n, rsi = a, rdx = out

	xorq	%rcx, %rcx              # element index
	movq	%rdi, %r9
	andq	$-4, %r9                # r9 = n rounded down to a multiple of 4

	vpxor	%ymm3, %ymm3, %ymm3      # permanent zero vector
	vpxor	%ymm2, %ymm2, %ymm2      # replicated running total, initially 0

	cmpq	%r9, %rcx
	jae	.Lremainder_setup

.Lvector_loop:
	vmovdqu	(%rsi,%rcx,8), %ymm0     # ymm0 = (x0, x1, x2, x3)

	# Shift by one 64-bit element within each 128-bit half:
	# (x0, x1, x2, x3) -> (0, x0, 0, x2)
	vpslldq	$8, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0      # (x0, x0+x1, x2, x2+x3)

	# Replicate lane 1, containing x0+x1.
	vpermq	$0x55, %ymm0, %ymm1      # all lanes = x0+x1

	# Keep the replicated sum only in the upper two 64-bit lanes:
	# ymm1 = (0, 0, x0+x1, x0+x1)
	vpblendd $0xf0, %ymm1, %ymm3, %ymm1

	# Local inclusive prefix sums:
	# (x0, x0+x1, x0+x1+x2, x0+x1+x2+x3)
	vpaddq	%ymm1, %ymm0, %ymm0

	# Add the total of all preceding blocks.
	vpaddq	%ymm2, %ymm0, %ymm0

	vmovdqu	%ymm0, (%rdx,%rcx,8)

	# Replicate lane 3, the total through the end of this block.
	vpermq	$0xff, %ymm0, %ymm2

	addq	$4, %rcx
	cmpq	%r9, %rcx
	jb	.Lvector_loop

.Lremainder_setup:
	vmovq	%xmm2, %r8              # scalar carry = final vector total

	cmpq	%rdi, %rcx
	jae	.Ldone

.Lscalar_loop:
	movq	(%rsi,%rcx,8), %rax
	addq	%r8, %rax               # rax = inclusive prefix through this index
	movq	%rax, (%rdx,%rcx,8)
	movq	%rax, %r8

	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Lscalar_loop

.Ldone:
	vzeroupper
	ret

	.size	prefix_sum, .-prefix_sum

	.section .note.GNU-stack,"",@progbits
