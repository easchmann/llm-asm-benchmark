# prefix_sum(n, a, out)  --  x86-64, SysV, GNU as, AT&T syntax
#
#   s = 0;
#   for (i = 0; i < n; i++) { s += a[i]; out[i] = s; }
#
# Strategy: process 4 longs at a time with AVX2 (256-bit = 4x int64).
# Each block is locally scanned with a shift + add + shuffle; the running
# total s, kept broadcast across the lanes of %ymm6, is then added to the
# scanned block.  A 0..3 element scalar tail finishes the array.
# Only volatile registers are used; no stack, no calls.
#
#   %rdi = number of elements remaining   (in: n)
#   %rsi = pointer into a                 (in: a)
#   %rdx = pointer into out               (in: out)
#   %rax = tail running total s
#   %ymm5 = all-zero constant
#   %ymm6 = s, broadcast over all four 64-bit lanes

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	vpxor	%ymm5, %ymm5, %ymm5		# zero constant
	vpxor	%ymm6, %ymm6, %ymm6		# running total s = 0 (broadcast)

	cmpq	$8, %rdi
	jl	.Lsmall				# fewer than 8 elements: no 2x loop

	.p2align 4
.Lloop8:
	# ---------------- block 0: output[0..3] of this iteration ----------------
	vmovdqu	(%rsi), %ymm0			# ymm0 = [x0, x1, x2, x3]
	vpslldq	$8, %ymm0, %ymm1		# ymm1 = [ 0, x0,  0, x2] (128-bit lanes!)
	vpaddq	%ymm1, %ymm0, %ymm2		# ymm2 = [ x0, x0+x1, x2, x2+x3]
	vpermq	$0x55, %ymm2, %ymm3		# ymm3 = [x0+x1] broadcast (qword 1)
	vpblendd $0xf0, %ymm5, %ymm3, %ymm3	# ymm3 = [ 0, 0, x0+x1, x0+x1]
	vpaddq	%ymm3, %ymm2, %ymm2		# ymm2 = exclusive scan finished
	vpaddq	%ymm6, %ymm2, %ymm2		# add running total s
	vmovdqu	%ymm2, (%rdx)			# store out[0..3] of this block
	vpermq	$0xff, %ymm2, %ymm6		# s = top lane (broadcast)

	# ---------------- block 1: output[4..7] of this iteration ----------------
	vmovdqu	32(%rsi), %ymm0
	vpslldq	$8, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm2
	vpermq	$0x55, %ymm2, %ymm3
	vpblendd $0xf0, %ymm5, %ymm3, %ymm3
	vpaddq	%ymm3, %ymm2, %ymm2
	vpaddq	%ymm6, %ymm2, %ymm2
	vmovdqu	%ymm2, 32(%rdx)
	vpermq	$0xff, %ymm2, %ymm6

	addq	$64, %rsi
	addq	$64, %rdx
	subq	$8, %rdi
	cmpq	$8, %rdi
	jge	.Lloop8

.Lsmall:
	cmpq	$4, %rdi
	jl	.Ltail				# fewer than 4 left: scalar tail

	# ---------------- one leftover vector block (4 elements) ----------------
	vmovdqu	(%rsi), %ymm0
	vpslldq	$8, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm2
	vpermq	$0x55, %ymm2, %ymm3
	vpblendd $0xf0, %ymm5, %ymm3, %ymm3
	vpaddq	%ymm3, %ymm2, %ymm2
	vpaddq	%ymm6, %ymm2, %ymm2
	vmovdqu	%ymm2, (%rdx)
	vpermq	$0xff, %ymm2, %ymm6
	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rdi

	# ---------------- scalar tail: the last n mod 4 (0..3) elements ----------
.Ltail:
	vmovq	%xmm6, %rax			# rax = s  (lane 0 == s)
	testq	%rdi, %rdi
	jle	.Ldone

	.p2align 4
.Lsloop:
	addq	(%rsi), %rax
	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jne	.Lsloop

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
